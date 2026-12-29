/*
 *   File name: CloudFileJob.h
 *   Summary:	Change the online / offline state of files and wait for it
 *   License:	GPL V2 - See file LICENSE for details.
 */


#ifndef CloudFileJob_h
#define CloudFileJob_h

#include <QElapsedTimer>
#include <QObject>
#include <QStringList>
#include <QTimer>


namespace QDirStat
{
    /**
     * Helper class to make files online-only or available offline and to watch
     * them until they really have that state.
     *
     * The result is always taken from the files on disk, never from a timeout:
     * If this stops waiting, the files that did not change yet are reported as
     * "pending", not as failed.
     *
     * Do not hold on to pointers to instances of this class: Each instance
     * deletes itself after sending the finished() signal.
     **/
    class CloudFileJob: public QObject
    {
	Q_OBJECT

    public:

	/**
	 * Create a job for 'paths'. Use start() to start it.
	 **/
	CloudFileJob( const QStringList & paths, bool onlineOnly, QObject * parent );

	/**
	 * All files that this job was created for.
	 **/
	const QStringList & paths() const { return _paths; }

	/**
	 * 'true' if this makes files online-only, 'false' if it makes them
	 * available offline.
	 **/
	bool onlineOnly() const { return _onlineOnly; }

    public slots:

	/**
	 * Send the requests and start to watch the files.
	 **/
	void start();

    signals:

	/**
	 * Sent when the number of files that have the new state changes.
	 **/
	void progress( int doneCount, int totalCount );

	/**
	 * Sent once at the end. 'pending' are the files that do not have the
	 * new state (yet), 'errors' are the error messages.
	 **/
	void finished( CloudFileJob *	   job,
		       const QStringList & pending,
		       const QStringList & errors );

    protected slots:

	/**
	 * Check the state of the files on disk.
	 **/
	void checkFiles();

    protected:

	/**
	 * Return the files that do not have the new state yet.
	 **/
	QStringList pendingFiles() const;

	QStringList	_paths;
	QStringList	_errors;
	bool		_onlineOnly;
	bool		_requestsSent;
	int		_doneCount;
	QTimer		_timer;
	QElapsedTimer	_sinceLastChange;

    };	// class CloudFileJob

}	// namespace QDirStat


#endif	// CloudFileJob_h
