/*
 *   File name: CloudFileJob.cpp
 *   Summary:	Change the online / offline state of files and wait for it
 *   License:	GPL V2 - See file LICENSE for details.
 */


#include <QPointer>

#include "CloudFileJob.h"
#include "CloudFiles.h"
#include "Logger.h"

#define CHECK_INTERVAL_MILLISEC		500

// How long to wait without any change until giving up to watch the files.
// Downloads can take long, and there is no change until a file is complete.

#define MAX_WAIT_ONLINE_ONLY_MILLISEC	(     20*1000 )
#define MAX_WAIT_DOWNLOAD_MILLISEC	( 30*60*1000 )
#define MAX_WAIT_AFTER_ERROR_MILLISEC	(      5*1000 )

using namespace QDirStat;


CloudFileJob::CloudFileJob( const QStringList & paths,
			    bool		onlineOnly,
			    QObject *		parent ):
    QObject( parent ),
    _paths( paths ),
    _onlineOnly( onlineOnly ),
    _requestsSent( false ),
    _doneCount( 0 )
{
    _timer.setInterval( CHECK_INTERVAL_MILLISEC );

    connect( &_timer, SIGNAL( timeout()	   ),
	     this,    SLOT  ( checkFiles() ) );
}


void CloudFileJob::start()
{
    logInfo() << "Making " << _paths.size() << " files "
	      << ( _onlineOnly ? "online-only" : "available offline" ) << endl;

    QPointer<CloudFileJob> self( this );

    CloudFiles::requestState( _paths, _onlineOnly,
			      [self]( const QStringList & errors )
			      {
				  if ( self )
				  {
				      self->_errors	  = errors;
				      self->_requestsSent = true;
				      self->_sinceLastChange.start();
				      self->checkFiles();
				  }
			      } );
    _sinceLastChange.start();
    _timer.start();
}


QStringList CloudFileJob::pendingFiles() const
{
    QStringList pending;

    foreach ( const QString & path, _paths )
    {
	if ( CloudFiles::isOnlineOnly( path ) != _onlineOnly )
	    pending << path;
    }

    return pending;
}


void CloudFileJob::checkFiles()
{
    QStringList pending	  = pendingFiles();
    int		doneCount = _paths.size() - pending.size();

    if ( doneCount != _doneCount )
    {
	_doneCount = doneCount;
	_sinceLastChange.start();
	emit progress( _doneCount, _paths.size() );
    }

    if ( ! _requestsSent )
	return;

    qint64 maxWait = _onlineOnly ? MAX_WAIT_ONLINE_ONLY_MILLISEC : MAX_WAIT_DOWNLOAD_MILLISEC;

    if ( ! _errors.isEmpty() && _errors.size() >= pending.size() )
	maxWait = MAX_WAIT_AFTER_ERROR_MILLISEC;

    if ( pending.isEmpty() || _sinceLastChange.elapsed() > maxWait )
    {
	_timer.stop();

	foreach ( const QString & error, _errors )
	    logWarning() << error << endl;

	logInfo() << _doneCount << " of " << _paths.size() << " files are now "
		  << ( _onlineOnly ? "online-only" : "available offline" ) << endl;

	emit finished( this, pending, _errors );
	deleteLater();
    }
}
