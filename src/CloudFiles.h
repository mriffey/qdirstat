/*
 *   File name: CloudFiles.h
 *   Summary:	Access to the online / offline state of cloud storage files
 *   License:	GPL V2 - See file LICENSE for details.
 */


#ifndef CloudFiles_h
#define CloudFiles_h

#include <functional>

#include <QString>
#include <QStringList>


namespace QDirStat
{
    /**
     * Functions for files that are managed by a cloud storage client.
     *
     * Right now, this supports only Dropbox on macOS, and only if Dropbox uses
     * the macOS File Provider (i.e. if the Dropbox folder is in
     * ~/Library/CloudStorage).
     *
     * An "online-only" file has its normal byte size, but its content is not
     * on the local disk, so it uses 0 blocks. Opening it downloads the content.
     *
     * On all other platforms, those functions do nothing: isDropboxFile() and
     * isOnlineOnly() always return 'false'.
     **/
    namespace CloudFiles
    {
	/**
	 * Return 'true' if 'path' is inside a Dropbox folder that is managed
	 * by the macOS File Provider. This does not cause any download.
	 **/
	bool isDropboxFile( const QString & path );

	/**
	 * Return 'true' if the content of the file is not on the local disk.
	 * This checks the file on disk, not the DirTree. This does not cause
	 * any download.
	 **/
	bool isOnlineOnly( const QString & path );

	/**
	 * Callback for requestState(). 'errors' is empty if all requests were
	 * accepted.
	 **/
	typedef std::function<void( const QStringList & errors )> ResultCallback;

	/**
	 * Ask Dropbox to make files online-only (onlineOnly == true) or
	 * available offline (onlineOnly == false).
	 *
	 * This returns immediately. 'callback' is called in the main thread
	 * when all requests are sent. That does not mean that the new state is
	 * already reached: A download may still take a long time. Use
	 * isOnlineOnly() to check.
	 *
	 * Files with changes that are not uploaded yet are never made
	 * online-only; they are reported as errors.
	 **/
	void requestState( const QStringList & paths,
			   bool		       onlineOnly,
			   ResultCallback      callback );

    }	// namespace CloudFiles

}	// namespace QDirStat


#endif	// CloudFiles_h
