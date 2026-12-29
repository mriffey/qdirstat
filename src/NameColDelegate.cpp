/*
 *   File name: NameColDelegate.cpp
 *   Summary:	DirTreeView delegate for the name column
 *   License:	GPL V2 - See file LICENSE for details.
 */


#include <QApplication>
#include <QPainter>
#include <QPainterPath>
#include <QStyle>

#include "NameColDelegate.h"
#include "DirTreeModel.h"

#define CLOUD_MARGIN	6

using namespace QDirStat;


void NameColDelegate::paint( QPainter *			  painter,
			     const QStyleOptionViewItem & option,
			     const QModelIndex &	  index ) const
{
    if ( ! index.data( OnlineOnlyRole ).toBool() )
    {
	QStyledItemDelegate::paint( painter, option, index );
	return;
    }

    QStyleOptionViewItem opt( option );
    initStyleOption( &opt, index );

    const QWidget * widget = option.widget;
    QStyle *	    style  = widget ? widget->style() : QApplication::style();
    QSize	    cloud  = cloudSize( opt );

    // Draw the background for the complete cell, then the icon and the text
    // with some space left for the cloud.

    style->drawPrimitive( QStyle::PE_PanelItemViewItem, &opt, painter, widget );
    opt.rect.setWidth( qMax( 0, opt.rect.width() - cloud.width() - CLOUD_MARGIN ) );
    style->drawControl( QStyle::CE_ItemViewItem, &opt, painter, widget );

    // The cloud belongs directly after the text or, if the text is too long
    // and was elided, at the end of the cell.

    QRect textRect  = style->subElementRect( QStyle::SE_ItemViewItemText, &opt, widget );
    int	  textWidth = opt.fontMetrics.horizontalAdvance( opt.text );
    int	  margin    = style->pixelMetric( QStyle::PM_FocusFrameHMargin, &opt, widget ) + 1;
    int	  x	    = qMin( textRect.left() + margin + textWidth, opt.rect.right() ) + CLOUD_MARGIN;

    if ( x + cloud.width() > option.rect.right() + 1 )
	x = option.rect.right() + 1 - cloud.width();

    if ( x < option.rect.left() )	// The column is extremely narrow
	return;

    QPalette::ColorGroup group = option.state & QStyle::State_Active ? QPalette::Active : QPalette::Inactive;
    QPalette::ColorRole	 role  = option.state & QStyle::State_Selected ? QPalette::HighlightedText : QPalette::Text;

    drawCloud( painter,
	       QRectF( x, option.rect.center().y() - cloud.height() / 2.0 + 0.5,
		       cloud.width(), cloud.height() ),
	       opt.palette.color( group, role ) );
}


QSize NameColDelegate::sizeHint( const QStyleOptionViewItem & option,
				 const QModelIndex &	      index ) const
{
    QSize size = QStyledItemDelegate::sizeHint( option, index );

    if ( index.data( OnlineOnlyRole ).toBool() )
	size.rwidth() += cloudSize( option ).width() + CLOUD_MARGIN;

    return size;
}


QSize NameColDelegate::cloudSize( const QStyleOptionViewItem & option )
{
    int height = qMax( 8, option.fontMetrics.ascent() - 1 );

    return QSize( qRound( height * 1.45 ), height );
}


void NameColDelegate::drawCloud( QPainter *	painter,
				 const QRectF & rect,
				 const QColor & color )
{
    // The coordinates are for a cloud with a width of 1.45 and a height of 1.0

    QPainterPath path;
    path.setFillRule( Qt::WindingFill );
    path.addEllipse( QRectF( 0.05, 0.42, 0.52, 0.52 ) );		// left
    path.addEllipse( QRectF( 0.30, 0.06, 0.70, 0.70 ) );		// top
    path.addEllipse( QRectF( 0.84, 0.36, 0.56, 0.58 ) );		// right
    path.addRect   ( QRectF( 0.31, 0.50, 0.81, 0.44 ) );		// bottom

    QTransform transform;
    transform.translate( rect.x(), rect.y() );
    transform.scale( rect.width() / 1.45, rect.height() );

    painter->save();
    painter->setRenderHint( QPainter::Antialiasing );
    painter->setPen( QPen( color, 1.2 ) );
    painter->setBrush( Qt::NoBrush );
    painter->drawPath( transform.map( path.simplified() ) );
    painter->restore();
}
