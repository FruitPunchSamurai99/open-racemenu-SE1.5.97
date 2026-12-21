// SkyUI's list scrollbar (DLCScrollBar from skyui/inventorylists.swf): the authored
// track, thumb and arrow symbols with their up/over/down/disabled states. Only layout
// and scrolling live here; nothing is drawn. The list owner supplies
// `bar._parent.onScrollTo(offset)` and calls update() whenever it renders.
class openrm.ScrollBar
{
    static var MIN_THUMB=20;

    // The length a bar was given in the SWF: its instance is stretched to it there.
    static function authored(bar)
    {
        if(bar.span0==undefined){
            bar.arrow=bar.track._y;bar.span0=Math.round((bar.downArrow._y+bar.arrow)*bar._yscale/100);bar._yscale=100;
        }
        return bar.span0;
    }
    // height: undefined = as authored.
    static function update(bar,offset,count,total,height)
    {
        if(bar==undefined)return;
        var full=openrm.ScrollBar.authored(bar);if(height==undefined)height=full;
        var max=Math.max(0,total-count);
        bar.offset=offset;bar.count=count;bar.total=total;bar.max=max;bar.span=height;
        bar._visible=max>0;if(!bar._visible)return;
        if(!bar.ready)openrm.ScrollBar.init(bar);
        var a=bar.arrow;var trackHeight=Math.max(1,height-2*a);
        bar.upArrow._y=0;bar.track._y=a;bar.track._height=trackHeight;bar.downArrow._y=height-a;
        var thumbHeight=Math.max(openrm.ScrollBar.MIN_THUMB,Math.round(trackHeight*count/total));
        bar.thumb._height=thumbHeight;bar.thumbRange=trackHeight-thumbHeight;
        if(!bar.dragging)bar.thumb._y=a+Math.round(bar.thumbRange*offset/max);
        bar.upArrow.gotoAndStop(offset>0?(bar.upArrow.pressed?"down":"up"):"disabled");
        bar.downArrow.gotoAndStop(offset<max?(bar.downArrow.pressed?"down":"up"):"disabled");
    }
    static function scrollTo(bar,offset)
    {
        offset=Math.max(0,Math.min(bar.max,Math.round(offset)));
        if(offset!=bar.offset&&typeof bar._parent.onScrollTo=="function")bar._parent.onScrollTo(offset);
    }
    static function init(bar)
    {
        bar.ready=true;
        var parts=[bar.upArrow,bar.downArrow,bar.thumb,bar.track];
        for(var i=0;i<parts.length;i++){
            var p=parts[i];p.bar=bar;p.useHandCursor=false;p.tabEnabled=false;
            // Authored labels: up 1, over 11, down 21, disabled 31.
            p.onRollOver=function(){if(!this.pressed&&this._currentframe<31)this.gotoAndStop("over");};
            p.onRollOut=function(){if(!this.pressed)openrm.ScrollBar.restState(this);};
        }
        bar.upArrow.onPress=function(){this.pressed=true;openrm.ScrollBar.scrollTo(this.bar,this.bar.offset-1);this.gotoAndStop("down");};
        bar.downArrow.onPress=function(){this.pressed=true;openrm.ScrollBar.scrollTo(this.bar,this.bar.offset+1);this.gotoAndStop("down");};
        bar.upArrow.onRelease=bar.upArrow.onReleaseOutside=bar.downArrow.onRelease=bar.downArrow.onReleaseOutside=function(){this.pressed=false;openrm.ScrollBar.restState(this);};
        // A click on the track pages towards the pointer.
        bar.track.onPress=function(){var b=this.bar;var page=Math.max(1,b.count-1);openrm.ScrollBar.scrollTo(b,b.offset+(b._ymouse<b.thumb._y?-page:page));};
        bar.track.onRelease=bar.track.onReleaseOutside=function(){openrm.ScrollBar.restState(this);};
        bar.thumb.onPress=function(){
            var b=this.bar;b.dragging=true;b.grab=b._ymouse-this._y;this.pressed=true;this.gotoAndStop("down");
            this.onMouseMove=function(){var bb=this.bar;var y=Math.max(0,Math.min(bb.thumbRange,bb._ymouse-bb.grab-bb.arrow));this._y=bb.arrow+y;
                if(bb.thumbRange>0)openrm.ScrollBar.scrollTo(bb,y/bb.thumbRange*bb.max);};
        };
        bar.thumb.onRelease=bar.thumb.onReleaseOutside=function(){
            var b=this.bar;delete this.onMouseMove;b.dragging=false;this.pressed=false;openrm.ScrollBar.restState(this);
            openrm.ScrollBar.update(b,b.offset,b.count,b.total,b.span);
        };
    }
    static function restState(part)
    {
        var b=part.bar;
        if(part==b.upArrow)part.gotoAndStop(b.offset>0?"up":"disabled");
        else if(part==b.downArrow)part.gotoAndStop(b.offset<b.max?"up":"disabled");
        else part.gotoAndStop("up");
    }
}
