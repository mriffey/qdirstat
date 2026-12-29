/*
 *   File name: CloudFiles_mac.mm
 *   Summary:	Access to the online / offline state of cloud storage files
 *   License:	GPL V2 - See file LICENSE for details.
 */


#import <Foundation/Foundation.h>
#import <objc/message.h>

#include <sys/stat.h>
#include <sys/xattr.h>

#include <QCoreApplication>

#include "CloudFiles.h"

#if ! __has_feature( objc_arc )
#  error "This file needs -fobjc-arc"
#endif

#define FP_DOMAIN_XATTR		"com.apple.file-provider-domain-id"
#define DROPBOX_FP		"com.getdropbox.dropbox.fileprovider"
#define DROPBOX_ONLINE_ONLY	@"com.getdropbox.dropbox.fileprovider.action.make_online_only"
#define DROPBOX_OFFLINE		@"com.getdropbox.dropbox.fileprovider.action.make_offline"

#define ITEMS_PER_REQUEST	100
#define REQUEST_TIMEOUT_SEC	60

// Why this uses a private API
// ---------------------------
//
// There is a public API to evict a file from the local disk and to download it
// again: -[NSFileManager evictUbiquitousItemAtURL:error:] and
// -[NSFileManager startDownloadingUbiquitousItemAtURL:error:]. But the evict
// call fails with NSFileProviderErrorDomain -2008 ("cannot be evicted") for all
// files that are set to "available offline" in Dropbox, either directly or
// because one of their parent folders is. This is the most common case.
//
// So this uses the "make online-only" and "make available offline" actions of
// the Dropbox File Provider extension: Those are the same ones that are in the
// Finder context menu. They change the Dropbox setting as well as the file.
//
// There is no public API to start such an action from another application, so
// this uses FPItemManager and FPVendorDefinedActionOperation. All of this is
// looked up at runtime. If anything is missing in a future macOS version, this
// falls back to the public API.


using namespace QDirStat;


bool CloudFiles::isDropboxFile( const QString & path )
{
    // The root directory of each File Provider domain has an extended attribute
    // with the ID of the provider. Go up in the tree until it is found.

    QString dir = path;

    while ( true )
    {
	int pos = dir.lastIndexOf( '/' );

	if ( pos <= 0 )
	    return false;

	dir.truncate( pos );

	char	buffer[ 512 ];
	ssize_t len = getxattr( dir.toUtf8(), FP_DOMAIN_XATTR,
				buffer, sizeof( buffer ), 0, 0 );
	if ( len > 0 )
	    return QByteArray( buffer, len ).startsWith( DROPBOX_FP );
    }
}


bool CloudFiles::isOnlineOnly( const QString & path )
{
    struct stat statInfo;

    if ( lstat( path.toUtf8(), &statInfo ) != 0 )
	return false;

    return S_ISREG( statInfo.st_mode ) && ( statInfo.st_flags & SF_DATALESS );
}


static QString errorText( NSString * path, NSError * error )
{
    NSError * cause = error.userInfo[ NSUnderlyingErrorKey ];

    if ( ! cause )
	cause = error;

    NSString * text = cause ? cause.localizedDescription : @"Unknown error";

    return QString( "%1: %2" )
	.arg( QString::fromNSString( path ) )
	.arg( QString::fromNSString( text ) );
}


/**
 * Get the private FPItemManager or nil if it is not available.
 **/
static id itemManager()
{
    [[NSBundle bundleWithPath: @"/System/Library/Frameworks/FileProvider.framework"] load];

    Class managerClass	 = NSClassFromString( @"FPItemManager" );
    Class operationClass = NSClassFromString( @"FPVendorDefinedActionOperation" );
    SEL	  getManager	 = NSSelectorFromString( @"defaultManager" );

    if ( ! [managerClass respondsToSelector: getManager] ||
	 ! [managerClass instancesRespondToSelector: NSSelectorFromString( @"itemForURL:error:" )] ||
	 ! [operationClass isSubclassOfClass: [NSOperation class]] ||
	 ! [operationClass instancesRespondToSelector: NSSelectorFromString( @"initWithActionIdentifier:providerDomainID:itemIdentifiers:" )] ||
	 ! [operationClass instancesRespondToSelector: NSSelectorFromString( @"setActionCompletionBlock:" )] )
    {
	return nil;
    }

    return ( (id (*)( id, SEL )) objc_msgSend )( managerClass, getManager );
}


/**
 * Run a Dropbox action for a number of items and wait until Dropbox confirms
 * it. Return the error or nil if there was none.
 *
 * If there is no answer in time, this also returns nil: This does not mean
 * that the action failed. The caller has to check the state of the files.
 **/
static NSError * runDropboxAction( NSString * action, NSString * domainId, NSArray * itemIds )
{
    Class operationClass = NSClassFromString( @"FPVendorDefinedActionOperation" );

    NSOperation * operation =
	( (id (*)( id, SEL, id, id, id )) objc_msgSend )
	( [operationClass alloc],
	  NSSelectorFromString( @"initWithActionIdentifier:providerDomainID:itemIdentifiers:" ),
	  action, domainId, itemIds );

    if ( ! operation )
	return [NSError errorWithDomain: NSCocoaErrorDomain code: NSFeatureUnsupportedError userInfo: nil];

    dispatch_semaphore_t done	= dispatch_semaphore_create( 0 );
    __block NSError *	 result = nil;

    ( (void (*)( id, SEL, id )) objc_msgSend )
	( operation,
	  NSSelectorFromString( @"setActionCompletionBlock:" ),
	  ^( NSError * error )
	  {
	      result = error;
	      dispatch_semaphore_signal( done );
	  } );

    NSOperationQueue * queue = [[NSOperationQueue alloc] init];
    [queue addOperation: operation];

    if ( dispatch_semaphore_wait( done, dispatch_time( DISPATCH_TIME_NOW, REQUEST_TIMEOUT_SEC * NSEC_PER_SEC ) ) != 0 )
	return nil;

    return result;
}


/**
 * Use the public API to change the state of one file.
 **/
static NSError * runPublicApi( NSURL * url, bool onlineOnly )
{
    NSFileManager * fileManager = [[NSFileManager alloc] init];
    NSError *	    error	= nil;

    BOOL ok = onlineOnly ?
	[fileManager evictUbiquitousItemAtURL: url error: &error] :
	[fileManager startDownloadingUbiquitousItemAtURL: url error: &error];

    if ( ok )
	return nil;

    return error ? error : [NSError errorWithDomain: NSCocoaErrorDomain code: NSFileWriteUnknownError userInfo: nil];
}


/**
 * Send all requests. This blocks, so it is called in a background thread.
 * Don't use the Logger here; it is not thread-safe.
 **/
static QStringList sendRequests( NSArray<NSURL *> * urls, bool onlineOnly )
{
    QStringList errors;
    id		manager = itemManager();
    NSString *	action	= onlineOnly ? DROPBOX_ONLINE_ONLY : DROPBOX_OFFLINE;

    // Domain ID -> items; there is one domain for each Dropbox account
    NSMutableDictionary<NSString *, NSMutableArray *> * itemIds	 = [NSMutableDictionary dictionary];
    NSMutableDictionary<NSString *, NSMutableArray *> * itemUrls = [NSMutableDictionary dictionary];

    for ( NSURL * url in urls )
    {
	if ( onlineOnly )
	{
	    // Never remove the only copy of a file from this disk

	    NSNumber * uploaded = nil;
	    [url getResourceValue: &uploaded forKey: NSURLUbiquitousItemIsUploadedKey error: nil];

	    if ( ! uploaded.boolValue )
	    {
		errors << QString( "%1: Dropbox has not uploaded this file yet" )
		    .arg( QString::fromNSString( url.path ) );
		continue;
	    }
	}

	NSString * domainId = nil;
	id	   itemId   = nil;

	if ( manager )
	{
	    @try
	    {
		NSError * error = nil;
		id item = ( (id (*)( id, SEL, id, NSError * __autoreleasing * )) objc_msgSend )
		    ( manager, NSSelectorFromString( @"itemForURL:error:" ), url, &error );

		domainId = [item valueForKey: @"providerDomainID"];
		itemId	 = [item valueForKey: @"itemIdentifier"];
	    }
	    @catch ( NSException * ex )
	    {
		NSLog( @"No File Provider item: %@", ex );
		domainId = nil;
	    }
	}

	if ( domainId && itemId )
	{
	    if ( ! itemIds[ domainId ] )
	    {
		itemIds [ domainId ] = [NSMutableArray array];
		itemUrls[ domainId ] = [NSMutableArray array];
	    }

	    [itemIds [ domainId ] addObject: itemId];
	    [itemUrls[ domainId ] addObject: url];
	}
	else
	{
	    NSError * error = runPublicApi( url, onlineOnly );

	    if ( error )
		errors << errorText( url.path, error );
	}
    }

    for ( NSString * domainId in itemIds )
    {
	NSArray * ids = itemIds[ domainId ];

	for ( NSUInteger start = 0; start < ids.count; start += ITEMS_PER_REQUEST )
	{
	    NSRange   range = NSMakeRange( start, MIN( (NSUInteger) ITEMS_PER_REQUEST, ids.count - start ) );
	    NSError * error = nil;

	    @try
	    {
		error = runDropboxAction( action, domainId, [ids subarrayWithRange: range] );
	    }
	    @catch ( NSException * ex )
	    {
		NSLog( @"Dropbox action failed: %@", ex );
		error = [NSError errorWithDomain: NSCocoaErrorDomain code: NSFeatureUnsupportedError userInfo: nil];
	    }

	    if ( error )
	    {
		NSLog( @"Dropbox action error: %@ - using the public API", error );

		for ( NSURL * url in [itemUrls[ domainId ] subarrayWithRange: range] )
		{
		    NSError * publicError = runPublicApi( url, onlineOnly );

		    if ( publicError )
			errors << errorText( url.path, publicError );
		}
	    }
	}
    }

    return errors;
}


void CloudFiles::requestState( const QStringList & paths,
			       bool		   onlineOnly,
			       ResultCallback	   callback )
{
    NSMutableArray<NSURL *> * urls = [NSMutableArray array];

    foreach ( const QString & path, paths )
	[urls addObject: [NSURL fileURLWithPath: path.toNSString() isDirectory: NO]];

    dispatch_async( dispatch_get_global_queue( QOS_CLASS_USER_INITIATED, 0 ),
		    ^{
			@autoreleasepool
			{
			    QStringList errors = sendRequests( urls, onlineOnly );

			    QMetaObject::invokeMethod( qApp,
						       [callback, errors]()
						       {
							   if ( callback )
							       callback( errors );
						       },
						       Qt::QueuedConnection );
			}
		    } );
}
