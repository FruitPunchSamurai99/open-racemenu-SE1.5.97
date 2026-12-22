class openracemenu.Camera
{
    var menu;var bridge;var position;var original;var rotation;var axes;var actorPosition;var yaw;var light;var zoomed;var selected;var offsets;var panOrigin;
    var rate;var secondary;var secondaryPressed;var vectors;
    function Camera(owner){this.menu=owner;this.bridge=owner.bridge;this.yaw=0;this.light=true;this.selected=0;this.rate=5;this.secondary=false;}
    // RaceMenu.onZoomClicked / onLightClicked: vanilla ZoomPC and RaceMenu's ToggleLight event.
    function toggleZoom(){this.zoomed=!this.zoomed;this.bridge.game("ZoomPC",[this.zoomed]);if(this.menu.mode==2)this.enter();}
    function toggleLight(){this.light=!this.light;this.bridge.event("RSM_ToggleLight","",this.light?1:0);if(this.menu.mode==2)this.render();}
    function secondaryKey(down){if(this.secondary==down)return;this.secondary=down;if(this.menu.mode==2){this.render();this.menu.bottomHints();}}
    // Camera keys: Sprint held = secondary (controller: each press switches); arrows move the
    // camera (primary) or rotate / dolly (secondary) by movementRate; Activate or
    // Enter raises the rate by 0.5, Tab lowers it (minimum 0.5). Press and hold.
    function handleKey(details,control)
    {
        var N=gfx.ui.NavigationCode;var nav=details.navEquivalent;var held=details.value=="keyDown"||details.value=="keyHold";
        if(control=="Sprint"){
            // One press can arrive twice on a controller.
            if(this.menu.platform==0)this.secondaryKey(held);
            else if(details.value=="keyDown"&&!(getTimer()-this.secondaryPressed<150)){this.secondaryPressed=getTimer();this.secondaryKey(!this.secondary);}
            return true;
        }
        if(!held)return false;
        if(nav==N.ENTER||control=="Activate"){this.rate+=.5;this.render();return true;}
        // Keyboard Tab = rate -. The controller's B also arrives as Tab: it goes back to the
        // sliders there (rate - is Back / Wait).
        if(nav==N.TAB&&this.menu.platform==0){this.rate=Math.max(.5,this.rate-.5);this.render();return true;}
        if(nav!=N.LEFT&&nav!=N.RIGHT&&nav!=N.UP&&nav!=N.DOWN)return false;
        var p=this.bridge.nativeCall("GetRaceSexCameraPos",[]);if(p==undefined)return true;
        if(this.vectors==undefined){
            var actor=this.bridge.nativeCall("GetPlayerPosition",[]);var dx=p.x-actor.x;var dy=p.y-actor.y;var d=Math.sqrt(dx*dx+dy*dy);
            if(!(d>0))return true;
            this.vectors={zoom:{x:dx/d,y:dy/d},move:{x:dy/d,y:-dx/d}};
        }
        var v=this.vectors;var r=this.rate;
        if(nav==N.LEFT||nav==N.RIGHT){
            var sign=nav==N.RIGHT?1:-1;
            if(this.secondary){if(this.rotation!=undefined)this.setValue(this.yaw+sign*r,"yaw");return true;}
            p.x-=sign*v.move.x*r;p.y-=sign*v.move.y*r;
        }else{
            var up=nav==N.UP?1:-1;
            if(this.secondary){p.x-=up*v.zoom.x*r;p.y-=up*v.zoom.y*r;}else p.z+=up*r;
        }
        this.bridge.nativeCall("SetRaceSexCameraPos",[p]);this.capture();this.render();return true;
    }
    function copy(p){return {x:p.x,y:p.y,z:p.z};}
    function enter()
    {
        this.vectors=undefined;this.capture();this.render();
    }
    function capture()
    {
        this.position=this.bridge.nativeCall("GetRaceSexCameraPos",[]);this.axes=this.bridge.nativeCall("GetRaceSexCameraRot",[]);
        this.actorPosition=this.bridge.nativeCall("GetPlayerPosition",[]);
        if(this.position==undefined||!isFinite(this.position.x)||!isFinite(this.position.y)||!isFinite(this.position.z))return false;
        if(this.original==undefined){this.original=this.copy(this.position);this.rotation=this.bridge.nativeCall("GetPlayerRotation",[]);}
        this.panOrigin=this.copy(this.position);this.offsets={x:0,y:0,z:0};
        return true;
    }
    function render()
    {
        openracemenu.Widgets.title(this.menu.ui.settings.title,"Camera");
        var available=this.position!=undefined;
        var rows=[{name:"Horizontal offset",display:openracemenu.Widgets.number(this.offsets.x),axis:"x",disabled:!available},
            {name:"Distance offset",display:openracemenu.Widgets.number(this.offsets.y),axis:"y",disabled:!available},
            {name:"Height offset",display:openracemenu.Widgets.number(this.offsets.z),axis:"z",disabled:!available},
            {name:"Character rotation",display:this.yaw+" deg",axis:"yaw",disabled:this.rotation==undefined},
            {name:"Face / body zoom",display:this.zoomed?"Face":"Body",axis:"zoom"},
            {name:"Face light",display:this.light?"On":"Off",axis:"light"},
            {name:"Reset camera",axis:"reset"}];
        if(this.actorPosition!=undefined&&available){var dx=this.position.x-this.actorPosition.x;var dy=this.position.y-this.actorPosition.y;var dz=this.position.z-this.actorPosition.z;rows.push({name:"Distance to character",display:openracemenu.Widgets.number(Math.sqrt(dx*dx+dy*dy+dz*dz)),disabled:true});}
        // All 20 rows of the shared panel: the Sliders page may have filled the last ones.
        openracemenu.Widgets.list(this.menu.ui.settings,rows,0,20,this.selected,this,"choose");
        this.menu.status((this.secondary?"Secondary: rotate / dolly":"Primary: move")+"   |   Rate "+this.rate+(this.menu.platform==0?"   |   Arrows move   Sprint hold: secondary   Activate / Tab: rate":""));
    }
    function hoverRow(clip,index){if(index>6)return false;this.selected=index;return true;}
    function choose(d)
    {
        for(var i=0;i<7;i++)if(this.menu.ui.settings["row"+i].data==d)this.selected=i;
        if(d.axis=="light")this.toggleLight();
        else if(d.axis=="zoom")this.toggleZoom();
        else if(d.axis=="reset")this.reset();
        else if(d.axis=="yaw")this.menu.editNumber("Character rotation",this.yaw,-180,180,1,this,"setValue","yaw");
        else this.menu.editNumber(d.name,this.offsets[d.axis],-1000,1000,.1,this,"setValue",d.axis);
    }
    function setValue(value,axis)
    {
        if(axis=="yaw"){
            this.yaw=value;var a=value*Math.PI/180;var c=Math.cos(a);var s=Math.sin(a);var out=[];
            for(var i=0;i<3;i++){out[i*3]=c*this.rotation[i*3]-s*this.rotation[i*3+1];out[i*3+1]=s*this.rotation[i*3]+c*this.rotation[i*3+1];out[i*3+2]=this.rotation[i*3+2];}
            this.bridge.nativeCall("SetPlayerRotation",[out]);
        }else{
            this.offsets[axis]=value;var a=this.axes==undefined?[1,0,0,0,1,0,0,0,1]:this.axes;var p=this.offsets;
            this.position={x:this.panOrigin.x+a[0]*p.x+a[1]*p.y+a[2]*p.z,y:this.panOrigin.y+a[3]*p.x+a[4]*p.y+a[5]*p.z,z:this.panOrigin.z+a[6]*p.x+a[7]*p.y+a[8]*p.z};
            this.bridge.nativeCall("SetRaceSexCameraPos",[this.copy(this.position)]);
        }
        if(this.menu.mode==2)this.render();
    }
    function zoom(delta)
    {
        // Native categories / face-body zoom may move the camera independently.
        // Read its current position, never apply a stale camera-panel snapshot.
        var p=this.bridge.nativeCall("GetRaceSexCameraPos",[]);
        if(p==undefined){this.bridge.game("ZoomPC",[delta>0]);return;}
        if(this.position==undefined||p.x!=this.position.x||p.y!=this.position.y||p.z!=this.position.z)if(!this.capture())return;
        this.setValue(Math.max(-1000,Math.min(1000,this.offsets.y-delta*2)),"y");
    }
    function reset(){this.restore();this.enter();}
    function restore(){if(this.original!=undefined&&isFinite(this.original.x))this.bridge.nativeCall("SetRaceSexCameraPos",[this.copy(this.original)]);if(this.rotation!=undefined)this.bridge.nativeCall("SetPlayerRotation",[this.rotation.slice()]);this.yaw=0;}
    function navigate(delta){this.selected=Math.max(0,Math.min(6,this.selected+delta));this.render();}
}
