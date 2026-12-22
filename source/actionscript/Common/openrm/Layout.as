// The Flash files decide where things are; scripts only read it here. Nothing in the
// menu's ActionScript repeats a position or size that is authored in a SWF:
//   home   where an instance was placed, read before a script moves it;
//   poses  the same instance in several labelled frames (panel per mode, tab up / over);
//   area   an invisible ORM_Area instance that marks a region without art of its own.
class openrm.Layout
{
    static function size(value){return Math.round(value*10)/10;}
    static function read(o){return {x:o._x,y:o._y,w:openrm.Layout.size(o._width),h:openrm.Layout.size(o._height)};}
    // Authored placement of a clip or text field. The first call has to come before the
    // script moves or resizes it; later calls return the same values.
    static function home(o)
    {
        if(o==undefined)return undefined;
        if(o.ormPlace==undefined)o.ormPlace=openrm.Layout.read(o);
        return o.ormPlace;
    }
    static function area(clip)
    {
        var place=openrm.Layout.home(clip);if(clip!=undefined)clip._visible=false;return place;
    }
    // Opacity of an ORM_Area that samples a look (disabled rows, menu behind the picker).
    static function look(clip)
    {
        if(clip.ormLook==undefined)clip.ormLook=Math.round(clip._alpha);
        clip._visible=false;return clip.ormLook;
    }
    // Visible width beyond the authored 1280 px on each side (21:9, 32:9). The clip has to
    // start at the left edge of the authored stage.
    static function overhang(clip)
    {
        var rect=Stage["visibleRect"];if(rect==undefined||!(rect.width>0))return {left:0,right:0};
        var a={x:rect.x,y:0};var b={x:rect.x+rect.width,y:0};clip.globalToLocal(a);clip.globalToLocal(b);
        return {left:Math.max(0,-a.x),right:Math.max(0,b.x-1280)};
    }
    // Moves instances and the places already read from them.
    static function shift(clip,names,dx)
    {
        for(var i=0;i<names.length;i++){var o=clip[names[i]];if(o==undefined)continue;o._x+=dx;if(o.ormPlace!=undefined)o.ormPlace.x+=dx;}
    }
    // {label:{child:place}}. Once a script moves a child its timeline no longer does, so
    // the poses are read when the movie starts.
    static function poses(clip,labels,children)
    {
        var out={};var frame=clip._currentframe;
        for(var i=0;i<labels.length;i++){
            clip.gotoAndStop(labels[i]);var pose={};
            for(var j=0;j<children.length;j++)pose[children[j]]=openrm.Layout.read(clip[children[j]]);
            out[labels[i]]=pose;
        }
        clip.gotoAndStop(frame);return out;
    }
    // Distance between two rows of a list, and how many rows it has.
    static function step(panel){return openrm.Layout.home(panel.row1).y-openrm.Layout.home(panel.row0).y;}
    static function rows(panel){var n=0;while(panel["row"+n]!=undefined)n++;return n;}
    // Pointer over a part of a clip, with some margin around small art.
    static function over(clip,part,margin)
    {
        var b=part.getBounds(clip);
        return clip._ymouse>=b.yMin-margin&&clip._ymouse<=b.yMax+margin&&openrm.Layout.overColumn(clip,part,margin);
    }
    static function overColumn(clip,part,margin)
    {
        var b=part.getBounds(clip);return clip._xmouse>=b.xMin-margin&&clip._xmouse<=b.xMax+margin;
    }
    // Slider rows: thumbRange is the way of the thumb, the track the area to grab.
    static function range(row){return openrm.Layout.area(row.thumbRange);}
    static function setThumb(row,fraction){var r=openrm.Layout.range(row);row.thumb._x=r.x+r.w*fraction;}
    static function dragged(row){var r=openrm.Layout.range(row);return Math.max(0,Math.min(1,(row._xmouse-r.x)/r.w));}
    static function overTrack(row){return openrm.Layout.overColumn(row,row.track,4);}
    static function sliderLabel(row){return openrm.Layout.home(row.track).x-2*openrm.Layout.home(row.label).x;}
    // Dropdowns: the background is authored around all rows and shrinks by the missing
    // ones; rowArea is the width of a row. With a scrollbar the rows end before it.
    static function dropdown(menu,shown,scrolling)
    {
        var back=openrm.Layout.home(menu.background);var row=openrm.Layout.area(menu.rowArea);
        menu.background._width=back.w;menu.background._height=back.h-(openrm.Layout.rows(menu)-shown)*openrm.Layout.step(menu);
        return scrolling?openrm.Layout.home(menu.scrollbar).x-2*row.x:row.w;
    }
    static function dropdownRow(row,width)
    {
        row.textField._width=width-openrm.Layout.home(row.textField).x-10;
        row.selectIndicator._width=width;row.background._width=width;
    }
    // A title whose authored text is in capitals ("PRESETS") stays in capitals.
    // openrm.ini [Text] bUppercaseTitles puts all of them in capitals.
    // Call before the first text is set.
    static function capitals(field)
    {
        if(_global.ormUppercaseTitles==true)field.ormCapitals=true;
        if(field.ormCapitals==undefined){var t=String(field.text);field.ormCapitals=t!=t.toLowerCase()&&t==t.toUpperCase();}
        return field.ormCapitals;
    }
    static function applyCapitals(field){if(field.ormCapitals)field.text=field.text.toUpperCase();}
}
