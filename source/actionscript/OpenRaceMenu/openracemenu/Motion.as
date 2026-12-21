// SkyUI-style menu transitions: clip properties (_alpha, _x, _y) eased towards a target.
// A new motion on a clip replaces the running one. Positions are relative to the clip's
// authored home position, remembered on first use.
class openracemenu.Motion
{
    // Moves a_clip to its home position plus (dx, dy) and alpha a_alpha, starting from the
    // given offsets / alpha (undefined: from where it is now).
    static function play(clip,ms,fromAlpha,toAlpha,fromDx,fromDy,toDx,toDy,done)
    {
        if(clip==undefined)return;
        openracemenu.Motion.stop(clip);
        if(clip.ormHomeX==undefined){clip.ormHomeX=clip._x;clip.ormHomeY=clip._y;}
        var start={a:fromAlpha==undefined?clip._alpha:fromAlpha,x:fromDx==undefined?clip._x-clip.ormHomeX:fromDx,y:fromDy==undefined?clip._y-clip.ormHomeY:fromDy};
        var end={a:toAlpha==undefined?100:toAlpha,x:toDx==undefined?0:toDx,y:toDy==undefined?0:toDy};
        var begun=getTimer();
        var step=function(){
            var t=Math.min(1,(getTimer()-begun)/Math.max(1,ms));var e=1-Math.pow(1-t,3);
            clip._alpha=start.a+(end.a-start.a)*e;
            clip._x=clip.ormHomeX+start.x+(end.x-start.x)*e;clip._y=clip.ormHomeY+start.y+(end.y-start.y)*e;
            if(t>=1){openracemenu.Motion.stop(clip);if(done!=undefined)done();}
        };
        step();clip.ormMotion=setInterval(step,16);
    }
    static function stop(clip){if(clip.ormMotion!=undefined){clearInterval(clip.ormMotion);clip.ormMotion=undefined;}}
    // Back to home, fully visible, no motion running.
    static function settle(clip)
    {
        openracemenu.Motion.stop(clip);
        if(clip.ormHomeX!=undefined){clip._x=clip.ormHomeX;clip._y=clip.ormHomeY;}
        clip._alpha=100;
    }
}
