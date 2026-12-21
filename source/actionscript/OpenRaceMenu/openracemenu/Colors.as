class openracemenu.Colors
{
    var menu;var bridge;var groups;var textures;var currentTint;var color;var colorScope;var colorMethod;var colorContext;
    var tintNames;var pickerInitial;var pickerLoader;var pickerListener;var pickerToken;var pickerTimeout;var pickerDirty;
    var colorMemory;var previewMethod;var previewTimer;var previewTime;var previewed;var pickerTint;var pickerGlow;
    var textureColors;var textureChanges;
    function Colors(owner)
    {
        this.menu=owner;this.bridge=owner.bridge;this.groups={};this.textures={};this.pickerToken=0;this.clearTextureColors();
        this.tintNames=["Freckles","Lips","Cheeks","Eyeliner","Upper eye socket","Lower eye socket","Skin tone","Warpaint","Frown lines","Lower cheeks","Nose","Chin","Neck","Forehead","Dirt"];
    }
    function addTextures(type,args)
    {
        if(this.textures[type]==undefined)this.textures[type]=[];
        for(var i=0;i<args.length;i++){var f=String(args[i]).split(";;");if(f.length<2||f[0]=="")continue;
            var found=false;for(var j=0;j<this.textures[type].length;j++)if(this.textures[type][j].path==f[1])found=true;
            if(!found)this.textures[type].push({name:f[0],path:f[1]});}
    }
    function addTints(group,args)
    {
        var list=[];var indices={};var nativeOrdinal=0;
        var expected={body:256,hand:257,feet:258,overlayFace:259};
        // RaceMenu takes each record on its own: skip an invalid one (keeping the
        // face mask ordinal aligned) instead of rejecting the whole snapshot.
        var menu=this.menu;var skipped=0;var skip=function(reason){if(skipped++==0)menu.diagnostic("Tint snapshot: skipped "+reason);if(group=="face")nativeOrdinal++;};
        for(var i=0;i<args.length;i++){
            if(String(args[i])=="")continue;
            var f=String(args[i]).split(";;");
            if(f.length<3||!openracemenu.Model.numeric(f[0])||!openracemenu.Model.numeric(f[1])||(f[3]!=undefined&&!openracemenu.Model.numeric(f[3]))){skip("invalid record");continue;}
            var type=Number(f[0]);
            var color=Number(f[1]);var glow=f[3]==undefined?0:Number(f[3]);
            if(Math.floor(type)!=type||Math.floor(color)!=color||color<-2147483648||color>4294967295||Math.floor(glow)!=glow||glow<-2147483648||glow>4294967295){skip("invalid packed value");continue;}
            if((expected[group]!=undefined&&type!=expected[group])||(group=="face"&&type!=128&&(type<0||type>14))){skip("unexpected region");continue;}
            var index=indices[type]==undefined?0:indices[type];indices[type]=index+1;
            var label=type==128?"Hair":type>=256?["Body","Hands","Feet","Face overlay"][type-256]:this.tintNames[type];
            var tint={name:label+(type==128?"":" "+(index+1)),type:type,index:index,color:Number(f[1]),texture:f[2],glow:f[3]==undefined?0:Number(f[3])};
            if(group=="face"&&type!=128)tint.nativeIndex=nativeOrdinal++;
            // Preserve valid empty slots. Native ordinal counts only masks,
            // independently of whether/where the separate hair record occurs.
            list.push(tint);
        }
        this.groups[group]=list;
        if(group=="face")this.restoreTextureColors();
        // Papyrus publishes the actor's actual colors after native slider changes.
        // Refresh row swatches without resetting a picker the user is editing.
        if(this.menu.modal.kind=="color"&&this.pickerTint!=undefined){
            var t=this.findTint(this.pickerTint.type,this.pickerTint.index);
            if(!this.pickerDirty&&this.colorMethod=="setSliderColor")t=this.sliderTint(this.colorContext.slider);
            if(t!=undefined){
                if(this.pickerDirty){if(this.pickerGlow)t.glow=this.color;else t.color=this.color;}
                else {
                    this.pickerTint=t;
                    if(this.colorMethod=="setSliderColor"){this.colorContext.type=t.type;this.colorContext.index=t.index;}
                    this.color=this.pickerGlow?t.glow:t.color;this.pickerInitial=this.color;this.renderPicker();
                }
            }
        }
        if(this.menu.mode==0)this.menu.refresh();
        this.menu.presets.tintsReceived(group);return true;
    }
    function capability(type)
    {
        if(type<256)return {enabled:true};
        var nio=this.bridge.nioverride;var region=["body","hand","feet","face"][type-256];var counts=nio[region];
        return {enabled:nio.bEnableOverlays!==false,slots:counts.iNumOverlays,spellSlots:counts.iSpellOverlays};
    }
    function editable(tint)
    {
        var cap=this.capability(tint.type);return cap.enabled&&(cap.slots==undefined||tint.index<Number(cap.slots));
    }
    function findTint(type,index)
    {
        for(var group in this.groups){var list=this.groups[group];
            for(var i=0;i<list.length;i++)if(list[i].type==type&&list[i].index==index)return list[i];}
        return undefined;
    }
    function clearTextureColors(){this.textureColors={};this.textureChanges={};}
    function rememberTextureColor(t,value)
    {
        if(t==undefined||t.type<0||t.type>14||!this.editable(t))return;
        this.textureColors[t.type]=value|0;delete this.textureChanges[t.type];
    }
    // A mask texture slider (makeup masks, War Paint, Dirt): "ChangeTintingMask", or a -1..n
    // slider followed by its colour slider, whatever callback the game gives it.
    function isMaskSlider(s)
    {
        if(s==undefined||s.addon||s.step==undefined)return false;
        if(s.callback=="ChangeTintingMask")return true;
        if(s.callback=="ChangeMaskColor"||s.min!=-1)return false;
        var list=this.menu.model.sliders;
        for(var i=0;i<list.length-1;i++)if(list[i]==s&&list[i+1].callback=="ChangeMaskColor"){
            return true;
        }
        return false;
    }
    // A mask slider whose colour is a separate colour slider right after it (War Paint,
    // Dirt): its masks are chosen in the browser. Masks with their own colour (Skin Tone,
    // makeup) keep the colour picker on their row.
    function browsableMask(s)
    {
        if(!this.isMaskSlider(s))return false;
        var list=this.menu.model.sliders;
        for(var i=0;i<list.length-1;i++)if(list[i]==s)return list[i+1].callback=="ChangeMaskColor";
        return false;
    }
    function maskType(s)
    {
        if(s==undefined||s.addon||(s.callback!="ChangeMaskColor"&&!this.isMaskSlider(s)))return undefined;
        // Metadata remains available for a disabled (-1) texture. Its index is
        // the mask type; the texture slider value selects the per-type slot.
        var info=s.value<0?this.bridge.nativeCall("GetSliderData",[s.id,0]):this.menu.sliderInfo(s);
        var type=this.validType(info);
        if(type==undefined&&s.callback!="ChangeMaskColor"){
            // An empty mask slider (-1) may answer without a usable type: the colour slider
            // that follows it belongs to the same mask.
            var list=this.menu.model.sliders;
            for(var i=0;i<list.length-1;i++)if(list[i]==s&&list[i+1].callback=="ChangeMaskColor")type=this.validType(this.menu.sliderInfo(list[i+1]));
        }
        return type;
    }
    function validType(info)
    {
        if(info==undefined||!openracemenu.Model.numeric(info.index))return undefined;
        var type=Number(info.index);return type>=0&&type<=14&&Math.floor(type)==type?type:undefined;
    }
    // The same 15-tint limit applies when a native tint slider would make a
    // hidden face tint visible (texture -1 -> any, or colour on an empty slot).
    function sliderAllowed(s,value)
    {
        var type=this.maskType(s);if(type==undefined||this.tintCount()<15)return true;
        if(s.callback=="ChangeTintingMask"){if(!(s.value<0&&value>=0))return true;}
        else{var tint=this.sliderTint(s);if(tint==undefined||(tint.color>>>24)!=0)return true;}
        this.limitNotice();return false;
    }
    function presetTintCount(data){var n=0;for(var i=0;i<data.tints.length;i++)if((data.tints[i].color>>>24)!=0)n++;return n;}
    function limitNotice()
    {
        this.menu.notice("Tint limit reached","Skyrim can show at most 15 face tints at once (war paint, dirt, scars and similar; hair colour does not count). Set another tint's opacity to 0 to free a slot.");
    }
    function changingSlider(s)
    {
        var type=this.maskType(s);if(type==undefined)return;
        delete this.textureChanges[type];
        // An explicit palette choice replaces the picker preference.
        if(s.callback=="ChangeMaskColor"){delete this.textureColors[type];return;}
        if(this.textureColors[type]==undefined||s.value<0||Math.floor(s.value)!=s.value)return;
        this.textureChanges[type]={slider:s,index:s.value,color:this.textureColors[type],generation:this.menu.model.generation,time:getTimer()};
    }
    function restoreTextureColors()
    {
        for(var type in this.textureChanges){
            var change=this.textureChanges[type];var s=change.slider;
            if(change.generation!=this.menu.model.generation||s.value!=change.index||getTimer()-change.time>5000){delete this.textureChanges[type];continue;}
            var tint=this.findTint(Number(type),change.index);
            // Wait for the existing PEX's post-slider snapshot. Inactive slots
            // in an older reply must never be re-enabled by a delayed color.
            if(tint==undefined||((tint.color>>>24)&255)==0)continue;
            // Duplicate snapshots can still contain the palette color while
            // the queued PEX setter runs. Keep the swatch stable, write once.
            if(change.applied)tint.color=change.color;
            else {change.applied=true;if((tint.color|0)!=change.color)this.applyTintColor(tint,change.color,false);}
        }
    }
    function sliderTint(s)
    {
        if(s.addon||s.step==undefined)return undefined;
        var type;var index=0;var active;
        if(s.callback=="ChangeHairColorPreset")type=128;
        else if(s.callback=="ChangeTintingMask"){type=this.maskType(s);index=Number(s.value);active=this.findTint(type,index);}
        else if(s.callback=="ChangeMaskColor")type=this.menu.sliderInfo(s).index;
        else return undefined;
        var list=this.groups.face;
        if(s.callback!="ChangeTintingMask"){
            // Several texture variants may share a mask type. The visible variant
            // carries opacity; use that slot rather than a translated label or ID.
            for(var i=0;i<list.length;i++)if(list[i].type==type){
                if(active==undefined||((list[i].color>>>24)&255)>((active.color>>>24)&255))active=list[i];
            }
        }
        if(active!=undefined)return active;
        // Every colour slider is a colour picker, whether or not RaceMenu's script has
        // reported the colours yet. Until it does (or if it never does), a
        // placeholder with the same type / index keeps the row a colour picker; colour
        // changes go to RaceMenu's script as usual. Its next tint list replaces it.
        if(type==undefined||isNaN(type)||!(index>=0)||(type!=128&&(type<0||type>14)))return undefined;
        if(list==undefined)list=this.groups.face=[];
        var placeholder={name:type==128?"Hair":(this.tintNames[type]==undefined?"Tint":this.tintNames[type])+" "+(index+1),type:type,index:index,color:type==128?0xFF808080:0,texture:"",glow:0,placeholder:true};
        list.push(placeholder);return placeholder;
    }
    // RaceMenu MAX_TINTS: at most 15 visible face tints (hair excluded). An empty
    // slot cannot gain colour once 15 are visible (the game shows at most 15).
    function tintCount(){var n=0;var list=this.groups.face;for(var i=0;i<list.length;i++)if(list[i].type!=128&&(list[i].color>>>24)!=0)n++;return n;}
    function tintAllowed(tint){
        if(tint==undefined||tint.type==128||tint.type>=256||(tint.color>>>24)!=0||this.tintCount()<15)return true;
        this.limitNotice();return false;
    }
    function openSlider(s)
    {
        this.menu.flush();var tint=this.sliderTint(s);
        if(tint==undefined||!this.tintAllowed(tint))return;
        this.picker(tint.color,this,"setSliderColor",{type:tint.type,index:tint.index,slider:s},"setSliderColor");
    }
    function setSliderColor(value,context)
    {
        var tint=this.findTint(context.type,context.index);if(tint==undefined)return;
        this.applyTintColor(tint,value,false);this.menu.refresh();
    }
    // Makeup (face tints and war paint) and one category per overlay region. A region is
    // listed only while SKEE has overlays enabled and gives it normal or spell slots.
    function groupName(group){return group=="face"?"Makeup":group=="body"?"Body paint":group=="hand"?"Hand paint":group=="feet"?"Foot paint":"Face paint";}
    function categoryGroups()
    {
        var list=["face"];var regions=["body","hand","feet","overlayFace"];
        for(var i=0;i<regions.length;i++){var cap=this.capability(256+i);if(cap.enabled&&(Number(cap.slots)||0)+(Number(cap.spellSlots)||0)>0)list.push(regions[i]);}
        return list;
    }
    function entries(group)
    {
        var list=[];var order=group!=undefined?[group]:["face","body","hand","feet","overlayFace"];
        for(var i=0;i<order.length;i++){var a=this.groups[order[i]];if(a!=undefined)for(var j=0;j<a.length;j++){
            if(!this.editable(a[j]))continue;
            if(a[j].type<128&&a[j].texture==""&&a[j].color==0)continue;
            if(group=="face"&&a[j].type==128)continue; // hair colour: the Hair Color slider
            var tint=a[j];list.push({name:tint.name,tint:tint,texture:tint.texture,controlScope:this,
                colorAction:"openTintColor",textureAction:tint.type==128?undefined:"openTintTexture"});}}
        return list;
    }
    function show(group){if(group==undefined)group="face";this.menu.leftList.show(this.groupName(group),this.entries(group),this,"editTint",0);}
    function editTint(tint)
    {
        if(tint.tint!=undefined)tint=this.findTint(tint.tint.type,tint.tint.index);
        if(!this.editable(tint)){this.menu.status("Overlay slot unavailable");return;}
        this.currentTint=tint;
        var rows=[{name:"Color / opacity",tint:tint,action:"color",controlScope:this,colorAction:"tintAction"},
            {name:"Texture",texture:tint.texture,action:"texture",controlScope:this,textureAction:tint.type==128?undefined:"tintAction",disabled:tint.type==128}];
        if(tint.type!=128)rows.push({name:"Enter texture path...",action:"path"});
        if(tint.type>=256)rows.push({name:"Glow color / intensity",tint:{color:tint.glow},action:"glow",controlScope:this,colorAction:"tintAction"});
        if(tint.type!=128)rows.push({name:"Clear opacity",action:"clear"});
        this.menu.leftList.show(tint.name,rows,this,"tintAction",1);
    }
    function openTintColor(d)
    {
        this.currentTint=this.findTint(d.tint.type,d.tint.index);
        if(this.currentTint!=undefined)this.tintAction({action:"color"});
    }
    function openTintTexture(d)
    {
        this.currentTint=this.findTint(d.tint.type,d.tint.index);
        if(this.currentTint!=undefined)this.browseTextures();
    }
    // The registered textures in the part browser, with image previews.
    function browseTextures(){this.menu.detailBrowser.openTextures(this.currentTint,this.textures[this.currentTint.type]);}
    function tintAction(d)
    {
        if(d.action=="color"){if(this.tintAllowed(this.currentTint))this.picker(this.currentTint.color,this,"setTintColor",false,"previewTintColor");}
        else if(d.action=="glow")this.picker(this.currentTint.glow,this,"setTintColor",true,"previewTintColor");
        else if(d.action=="texture")this.browseTextures();
        else if(d.action=="path")this.menu.inputDialog("Texture path",this.currentTint.texture,this,"setTexture");
        else if(d.action=="clear"){this.setTintColor(this.currentTint.color&0xFFFFFF,false);this.rememberTextureColor(this.currentTint,this.currentTint.color);}
    }
    function setTintColor(value,glow)
    {
        var t=this.currentTint;this.applyTintColor(t,value,glow);
        if(this.menu.leftList.active()&&this.menu.leftList.depth>0)this.editTint(t);
    }
    function previewTintColor(value,glow){this.applyTintColor(this.currentTint,value,glow);}
    function applyTintColor(t,value,glow)
    {
        if(!this.editable(t))return;
        var event;
        if(glow){t.glow=value;event="RSM_OverlayGlowColorChange";}
        else{t.color=value;event=t.type==128?"RSM_HairColorChange":t.type>=256?"RSM_OverlayColorChange":"RSM_TintColorChange";}
        var latest=this.findTint(t.type,t.index);if(latest!=undefined){if(glow)latest.glow=value;else latest.color=value;}
        this.bridge.event(event,String(value|0),t.type==128?0:t.type*1000+t.index);
        if(this.menu.mode==0)this.menu.refresh();
    }
    // Typed path (slot submenu): applied, the submenu shown again.
    function setTexture(path){var t=this.currentTint;if(!this.editable(t))return;this.applyTexture(t,path);this.editTint(t);}
    function applyTexture(t,path)
    {
        t.texture=path;
        var latest=this.findTint(t.type,t.index);if(latest!=undefined)latest.texture=path;
        this.bridge.event(t.type>=256?"RSM_OverlayTextureChange":"RSM_TintTextureChange",path,t.type*1000+t.index);
    }
    function hex(value){var s="#";for(var i=7;i>=0;i--)s+="0123456789ABCDEF".charAt((value>>>(i*4))&15);return s;}
    function picker(value,scope,method,context,liveMethod)
    {
        if(this.menu.modal!=undefined)this.menu.closeDialog();
        this.menu.endSliderDrag();this.menu.sculpt.endGesture();Selection.setFocus(null);this.menu.sound("UIMenuBladeOpenSD");
        this.color=value;this.pickerInitial=value;this.pickerDirty=false;this.colorScope=scope;this.colorMethod=method;this.colorContext=context;
        this.previewMethod=liveMethod;this.previewed=false;this.previewTime=undefined;
        this.pickerTint=scope==this?(method=="setSliderColor"?this.findTint(context.type,context.index):method=="setTintColor"?this.currentTint:undefined):undefined;
        this.pickerGlow=method=="setTintColor"&&context===true;
        this.menu.modal={kind:"color",title:"Color"};this.menu.ui.dialog._visible=false;this.menu.updateModalAppearance();this.menu.renderModeTabs();
        this.menu.ui.details._visible=false;this.menu.ui.parts._visible=false;
        if(this.menu.mode==3)this.menu.sculpt.render();
        this.menu.ui.settings.search.type="dynamic";this.menu.ui.settings.search.selectable=false;
        var host=this.menu.ui.colorPickerHost;host._visible=true;
        var token=++this.pickerToken;
        this.pickerListener={owner:this,token:token};
        this.pickerListener.onLoadInit=function(clip){this.owner.pickerLoaded(clip,this.token);};
        this.pickerListener.onLoadError=function(clip,errorCode,httpStatus){this.owner.pickerFailed(this.token,errorCode+(httpStatus>0?" / "+httpStatus:""));};
        this.pickerLoader=new MovieClipLoader();this.pickerLoader.addListener(this.pickerListener);
        this.pickerTimeout=setInterval(this,"pickerFailed",5000,token);
        if(!this.pickerLoader.loadClip("openrm/colorpicker.swf",host.content))this.pickerFailed(token,"Invalid load target");
    }
    function pickerView(){return this.menu.ui.colorPickerHost.content.ColorPicker;}
    function pickerLoaded(clip,token)
    {
        if(token!=this.pickerToken||this.menu.disposed||this.menu.modal.kind!="color")return;
        if(typeof clip.initialize!="function"){this.pickerFailed(token,"Missing initialize entry point");return;}
        clearInterval(this.pickerTimeout);this.pickerTimeout=undefined;
        clip._lockroot=true;clip._x=0;clip._y=0;
        var title=this.colorMethod=="setSliderColor"?this.colorContext.slider.name:"Color";
        clip.initialize({color:this.color,title:title,glow:this.colorContext===true,gamepad:this.menu.platform!=0},this);
    }
    function pickerFailed(token,reason)
    {
        if(token!=this.pickerToken||this.menu.modal.kind!="color")return;
        if(reason==undefined)reason="Load timed out";
        var message="Could not load openrm/colorpicker.swf ("+reason+") - click the color to retry";
        if(typeof this.bridge.api.Log=="function")this.bridge.api.Log("OpenRaceMenu: "+message);
        this.menu.closeDialog();this.menu.status(message);
    }
    function renderPicker(){this.pickerView().setColor(this.color,true);}
    function onColorPreview(value,dirty)
    {
        if(this.menu.modal.kind!="color")return;
        this.color=value;this.pickerDirty=dirty;
        if(!dirty||this.previewMethod==undefined)return;
        // Coalesce drag events before handing them to Papyrus. Apply and Cancel
        // cancel this timer so an old preview can never run after either action.
        if(this.previewTime==undefined||getTimer()-this.previewTime>=50)this.flushPreview();
        else if(this.previewTimer==undefined)this.previewTimer=setInterval(this,"flushPreview",50);
    }
    function flushPreview()
    {
        clearInterval(this.previewTimer);this.previewTimer=undefined;
        if(this.menu.modal.kind!="color"||this.previewMethod==undefined)return;
        this.colorScope[this.previewMethod](this.color,this.colorContext);
        this.previewTime=getTimer();this.previewed=true;
    }
    function onColorTextInput(enabled){this.bridge.textInput(enabled);}
    // Controller: Hex ARGB through Skyrim's text entry; the picker stays open.
    function onColorHexEntry(hex){this.menu.textEntry.open("Hex ARGB",hex,"",9,"0-9a-fA-F#",{scope:this,method:"hexEntered"});}
    function hexEntered(value){var picker=this.pickerView();if(picker.ready)picker.setHex(value);}
    function onColorTrace(message){if(typeof this.bridge.api.Log=="function")this.bridge.api.Log("OpenRaceMenu color picker "+message);}
    function onColorApply(value)
    {
        this.onColorTrace("onColorApply: modal="+this.menu.modal.kind+", method="+this.colorMethod+", scope="+(this.colorScope!=undefined));
        if(this.menu.modal.kind!="color")return;
        var scope=this.colorScope;var method=this.colorMethod;var ctx=this.colorContext;
        if(scope==this&&!this.pickerGlow)this.rememberTextureColor(this.pickerTint,value);
        this.menu.closeDialog(true);scope[method](value,ctx);
    }
    function onColorCancel(){if(this.menu.modal.kind=="color")this.menu.closeDialog();}
    // One saved colour for the session (Quicksave stores it, Quickload restores it).
    function onColorSave(color){this.colorMemory=color;this.menu.status("Color saved");}
    function onColorLoad(){return this.colorMemory;}
    function handleInput(details,code)
    {
        if(this.pickerView().ready)this.pickerView().handleInput(details,code);
        else if(details.value=="keyDown"&&(code==27||code==9||(details.navEquivalent=="gamepad_B"||details.navEquivalent=="tab"||details.navEquivalent=="escape-gamepad_B")))this.onColorCancel();
    }
    function closePicker(accepted)
    {
        this.pickerToken++;clearInterval(this.pickerTimeout);this.pickerTimeout=undefined;this.menu.sound("UIMenuBladeCloseSD");
        clearInterval(this.previewTimer);this.previewTimer=undefined;
        if(!accepted&&this.previewed)this.colorScope[this.previewMethod](this.pickerInitial,this.colorContext);
        this.pickerView().dispose();this.pickerLoader.removeListener(this.pickerListener);
        this.pickerLoader.unloadClip(this.menu.ui.colorPickerHost.content);this.menu.ui.colorPickerHost._visible=false;
        this.menu.ui.details._visible=false;this.menu.ui.parts._visible=this.menu.mode==3;
        this.menu.ui.settings.search.type="input";this.menu.ui.settings.search.selectable=true;
        this.pickerLoader=undefined;this.pickerListener=undefined;
        this.previewMethod=undefined;this.pickerTint=undefined;this.previewed=false;
    }
    function applyPreset(data)
    {
        // Called only after the post-load PEX snapshot has saved the new masks.
        // Keep native ordinal and per-type index separate. Legacy LoadTints
        // deliberately skips packed zero, so explicitly clear those slots via
        // their published address (including the editor's overlay tint array).
        var list=this.groups.face;
        for(var i=0;i<data.tints.length;i++)if((data.tints[i].color|0)==0){
            for(var j=0;j<list.length;j++)if(list[j].nativeIndex==data.tints[i].index){
                this.applyTintColor(list[j],0,false);break;
            }
        }
        if(openracemenu.Model.numeric(data.hairColor))this.bridge.event("RSM_HairColorChange",String((Number(data.hairColor)&0xFFFFFF)|0xFF000000),0);
    }
}
