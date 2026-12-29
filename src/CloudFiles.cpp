/*
 *   File name: CloudFiles.cpp
 *   Summary:	Access to the online / offline state of cloud storage files
 *   License:	GPL V2 - See file LICENSE for details.
 */


// Fallback for platforms without support for this.
// See CloudFiles_mac.mm for the real implementation.

#include "CloudFiles.h"

using namespace QDirStat;


bool CloudFiles::isDropboxFile( const QString & )
{
    return false;
}


bool CloudFiles::isOnlineOnly( const QString & )
{
    return false;
}


void CloudFiles::requestState( const QStringList & paths,
			       bool,
			       ResultCallback	   callback )
{
    QStringList errors;

    foreach ( const QString & path, paths )
	errors << QString( "%1: Not supported on this platform" ).arg( path );

    if ( callback )
	callback( errors );
}
