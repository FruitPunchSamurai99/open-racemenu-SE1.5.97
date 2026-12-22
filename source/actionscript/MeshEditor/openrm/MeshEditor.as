class openrm.MeshEditor
{
    var root;var ui;var owner;var ready;var disposed;var size;var scale;var imageReady;var imageWidth;var imageHeight;
    var loader;var listener;var timeout;var generation;var section;var textureURL="img://headMesh";
    function MeshEditor(movie)
    {
        this.root=movie;this.ui=movie.view;this.ready=false;this.disposed=false;this.imageReady=false;
        this.generation=0;this.section=0;this.root.controller=this;
        this.root.onEnterFrame=function(){this.controller.mount();};
    }
    function initialize(dimensions,host){this.size=dimensions;this.owner=host;if(this.ready)this.connect();}
    function mount()
    {
        if(this.ui.parts.row0==undefined)return;
        delete this.root.onEnterFrame;this.ready=true;
        this.button(this.ui.preview,"Preview only","preview");
        this.button(this.ui.retry,"Retry preview","retry");
        this.button(this.ui.brushTab,"Brushes","brushes");
        this.button(this.ui.partsTab,"Head parts","parts");
        this.button(this.ui.close,"Back to sliders","close");
        var input=this.ui.textureHost.input;input.controller=this;input.useHandCursor=false;input.tabEnabled=false;
        input.onPress=function(controllerIdx,keyboardOrMouse,button){if(button==undefined||button==0)this.controller.press();};
        input.onMouseMove=function(){this.controller.move();};
        input.onRelease=input.onReleaseOutside=function(){this.controller.release();};
        // Scaleform aux (right) mouse button.
        input.onPressAux=function(controllerIdx,keyboardOrMouse,button){if(button==1)this.controller.pressAux();};
        input.onReleaseAux=input.onReleaseOutsideAux=function(){this.controller.release();};
        if(this.owner!=undefined)this.connect();
    }
    function text(field,value){field.textAutoSize="shrink";// Skyrim translator lookup of "$<text>"; English stays when no entry exists.
        value=String(value);if(field.SetText==undefined&&value!=""&&value.charAt(0)!="$"&&value.indexOf("\n")<0&&isNaN(Number(value))){var key=value=="Name"||value=="Off"||value=="Options"||value=="Race"||value=="Weight"||value=="Ready Weapon"||value=="Shout"?"ORM_"+value:value;field.text="$"+key;if(field.text!="$"+key&&String(field.text).charAt(0)!="$")return;}if(field.SetText!=undefined)field.SetText(String(value));else field.text=String(value);}
    function button(clip,label,action)
    {
        this.text(clip.label,label);clip.controller=this;clip.action=action;
        clip.onRollOver=function(){this.gotoAndStop("Selected");if(this.action=="close")this.controller.owner.menu.tabWarning(0);};clip.onRollOut=function(){this.gotoAndStop("Default");};
        clip.onRelease=function(){if(this.controller.owner.menu.modal==undefined)this.controller.action(this.action);};clip.useHandCursor=false;
    }
    function action(name)
    {
        if(name=="preview")this.owner.partAction({action:"preview"});
        else if(name=="retry")this.loadTexture();
        else if(name=="close")this.owner.menu.setMode(0);
        else {this.owner.endGesture();this.owner.menu.focusPanel=name=="parts"?1:0;this.owner.menu.detailOffset=0;this.owner.render();}
    }
    function connect(){this.dock(this.owner.menu.wide);this.owner.editorReady(this);this.layout();this.loadTexture();}
    // Wide screens: the mesh docks left, the tools dock right.
    function dock(wide)
    {
        if(wide==undefined)return;
        openrm.Layout.shift(this.ui,["meshPanel","title","textureHost","textureArea","preview","retry","message","hint"],-wide.left);
        openrm.Layout.shift(this.ui,["tools","parts","brushTab","partsTab","close"],wide.right);
    }
    function layout()
    {
        // Native picking coordinates are pixels of the returned render target.
        // Scale its authored parent, never infer input coordinates from Stage size.
        var area=openrm.Layout.area(this.ui.textureArea);this.scale=Math.min(area.w/this.size.width,area.h/this.size.height);
        var clip=this.ui.textureHost;clip._x=area.x+(area.w-this.size.width*this.scale)/2;
        clip._y=area.y+(area.h-this.size.height*this.scale)/2;
        clip._xscale=clip._yscale=this.scale*100;
        clip.input._width=this.size.width;clip.input._height=this.size.height;
    }
    function press(){if(!this.disposed&&this.owner.menu.modal==undefined)this.owner.beginGesture(false);}
    function pressAux(){if(!this.disposed&&this.owner.menu.modal==undefined)this.owner.beginGesture(true);}
    function move(){if(!this.disposed&&this.owner.menu.modal==undefined&&this.owner.controlButton==undefined)this.owner.moveGesture();}
    function release(){if(!this.disposed&&this.owner.controlButton==undefined)this.owner.endGesture();}
    function loadTexture()
    {
        if(this.disposed||this.owner==undefined)return;
        this.owner.endGesture();this.unloadTexture();this.imageReady=false;this.ui.retry._visible=false;
        this.text(this.ui.message,"Loading mesh preview...");this.ui.message._visible=true;
        var token=++this.generation;this.listener={controller:this,token:token};
        this.listener.onLoadInit=function(clip){this.controller.loaded(this.token);};
        this.listener.onLoadError=function(clip,error){this.controller.failed(this.token,error);};
        this.loader=new MovieClipLoader();this.loader.addListener(this.listener);
        this.timeout=setInterval(this,"failed",5000,token,"Load timed out");
        if(!this.loader.loadClip(this.textureURL,this.ui.textureHost.content))this.failed(token,"Invalid texture target");
    }
    function loaded(token)
    {
        if(this.disposed||token!=this.generation)return;
        // img:// supplies an external texture, not a SWF with native-pixel
        // bounds. Normalize the loaded surface before fitting its parent.
        // The parent then has the same coordinates as SKEE's picking plane.
        var image=this.ui.textureHost.content;
        image._xscale=image._yscale=100;image._x=0;image._y=0;
        this.imageWidth=image._width;this.imageHeight=image._height;
        if(!(this.imageWidth>0&&this.imageHeight>0)||!isFinite(this.imageWidth)||!isFinite(this.imageHeight)){
            this.failed(token,"Invalid image dimensions");return;
        }
        image._width=this.size.width;image._height=this.size.height;
        clearInterval(this.timeout);this.timeout=undefined;this.imageReady=true;
        this.layout();this.ui.message._visible=false;this.ui.retry._visible=false;this.owner.render();
    }
    function failed(token,reason)
    {
        if(this.disposed||token!=this.generation)return;
        clearInterval(this.timeout);this.timeout=undefined;this.imageReady=false;this.ui.textureHost._visible=false;
        this.text(this.ui.message,"Mesh preview unavailable: "+reason+"\nCheck the SKEE renderer and shaders.");
        this.ui.message._visible=true;this.ui.retry._visible=true;this.owner.render();
    }
    function render(preview,focus,modal,cursor)
    {
        if(!this.ready)return;
        if(focus!=2)this.section=focus==1?1:0;
        var colorDialog=modal=="color";
        this.ui.preview._visible=this.ui.close._visible=modal==undefined;
        this.ui.tools._visible=this.section==0&&!colorDialog;this.ui.parts._visible=this.section==1&&!colorDialog;
        this.ui.brushTab._visible=this.ui.partsTab._visible=!colorDialog;
        this.ui.brushTab.gotoAndStop(this.section==0?"Selected":"Default");this.ui.partsTab.gotoAndStop(this.section==1?"Selected":"Default");
        this.ui.meshPanel._visible=!preview;this.ui.textureHost._visible=this.imageReady&&!preview;
        this.ui.textureHost.input.enabled=this.imageReady&&!preview&&modal==undefined;
        this.ui.message._visible=!this.imageReady&&!preview;this.ui.retry._visible=!this.imageReady&&this.timeout==undefined&&!preview;
        this.ui.cursor._visible=this.imageReady&&!preview&&focus==2&&modal==undefined;
        this.text(this.ui.preview.label,preview?"Back to mesh":"Preview only");
        this.text(this.ui.hint,preview?"Live character preview / sculpt session preserved":focus==2?"D-pad move | A paint | X rotate | Y pan | Triggers zoom":"Drag: brush | Space + drag: rotate | Shift + drag: pan | Wheel: zoom");
        this.updateCursor(cursor);
    }
    function point(){return {x:this.ui.textureHost._xmouse,y:this.ui.textureHost._ymouse};}
    function updateCursor(cursor){this.ui.cursor._x=this.ui.textureHost._x+cursor.x*this.scale;this.ui.cursor._y=this.ui.textureHost._y+cursor.y*this.scale;}
    function unloadTexture()
    {
        ++this.generation;clearInterval(this.timeout);this.timeout=undefined;
        if(this.loader!=undefined){this.loader.removeListener(this.listener);this.loader.unloadClip(this.ui.textureHost.content);}
        this.loader=undefined;this.listener=undefined;this.ui.textureHost._visible=false;
    }
    function dispose(){if(this.disposed)return;this.disposed=true;this.unloadTexture();delete this.root.onEnterFrame;this.owner=undefined;}
}
