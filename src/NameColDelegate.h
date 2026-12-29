/*
 *   File name: NameColDelegate.h
 *   Summary:	DirTreeView delegate for the name column
 *   License:	GPL V2 - See file LICENSE for details.
 */


#ifndef NameColDelegate_h
#define NameColDelegate_h

#include <QStyledItemDelegate>


namespace QDirStat
{
    /**
     * Item delegate for the name column in the DirTreeView.
     *
     * This adds a cloud icon after the name of online-only items, i.e. if the
     * content is only in a cloud storage like Dropbox and not on this disk.
     **/
    class NameColDelegate: public QStyledItemDelegate
    {
	Q_OBJECT

    public:

	NameColDelegate( QObject * parent ):
	    QStyledItemDelegate( parent )
	    {}

	/**
	 * Paint one cell in the view.
	 * Inherited from QStyledItemDelegate.
	 **/
	void paint( QPainter *			 painter,
		    const QStyleOptionViewItem & option,
		    const QModelIndex &		 index ) const Q_DECL_OVERRIDE;

	/**
	 * Return a size hint for one cell in the view.
	 * Inherited from QStyledItemDelegate.
	 **/
	QSize sizeHint( const QStyleOptionViewItem & option,
			const QModelIndex &	     index ) const Q_DECL_OVERRIDE;

    protected:

	/**
	 * Return the size of the cloud icon for 'option'.
	 **/
	static QSize cloudSize( const QStyleOptionViewItem & option );

	/**
	 * Draw the outline of a cloud.
	 **/
	static void drawCloud( QPainter *     painter,
			       const QRectF & rect,
			       const QColor & color );

    };	// class NameColDelegate

}	// namespace QDirStat


#endif	// NameColDelegate_h
