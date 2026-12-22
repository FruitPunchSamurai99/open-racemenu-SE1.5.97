// Host for the separately authored preset browser. Only explicit Apply enters
// Presets.loadFile; hover/context callbacks use the independent native actor.
class openracemenu.PresetHost
{
    var menu;var bridge;var loader;var listener;var view;var clip;var token;var timeout;var poll;var contextToken;var imageToken;var deadline;var entries;var details;var prefetchKey;
    function PresetHost(owner){this.menu=owner;this.bridge=owner.bridge;this.token=0;this.entries=[];}
    function api(name,args){var plugin=this.bridge.api.plugins.OpenRaceMenuPreviews;if(typeof plugin[name]!="function")return false;plugin[name].apply(plugin,args);return true;}
    function open()
    {
        this.close();var generation=++this.token;this.menu.ui.detailHost._visible=true;
        this.listener={owner:this,token:generation};
        this.listener.onLoadInit=function(clip){this.owner.loaded(clip,this.token);};
        this.listener.onLoadError=function(target,reason){this.owner.failed(this.token,reason);};
        this.loader=new MovieClipLoader();this.loader.addListener(this.listener);
        this.timeout=setInterval(this,"failed",5000,generation,"Loading timed out");
        if(!this.loader.loadClip("openrm/presets.swf",this.menu.ui.detailHost.content))this.failed(generation,"Invalid target");
    }
    function loaded(clip,generation)
    {
        if(generation!=this.token||this.menu.mode!=1||this.menu.disposed)return;
        if(typeof clip.initialize!="function"){this.failed(generation,"Missing entry point");return;}
        clearInterval(this.timeout);this.timeout=undefined;clip._lockroot=true;clip._x=clip._y=0;
        this.clip=clip;this.view=clip.PresetBrowser;
        clip.initialize({entries:[],indexing:true,columns:this.columns(),wide:this.menu.wide.left+this.menu.wide.right},this);clip.startIndex(this);
        this.poll=setInterval(this,"tick",16);this.menu.bottomHints();this.menu.status("");
    }
    function failed(generation,reason){if(generation!=this.token)return;this.close();this.menu.status("Could not load openrm/presets.swf ("+reason+")");}
    function readPresetFolder(path){var result=this.bridge.nativeCall("GetExternalFiles",[path,["*.jslot","*.slot"]]);return result==undefined?[]:result;}
    function onPresetIndex(entries,running,error){this.entries=entries;this.view.setEntries(entries,running);if(error!="")this.view.message(error);}
    function onPresetInteractive(){return this.menu.mode==1&&this.menu.modal==undefined&&this.menu.presets.sync==undefined&&!this.menu.disposed&&!this.menu.textEntry.active;}
    function onPresetTextInput(enabled){this.bridge.textInput(enabled);}
    // Preset details: mods (missing ones flagged), head parts,
    // colours and sliders from CharGen.ReadPreset, before anything is loaded.
    function readDetails(entry)
    {
        this.details=undefined;if(entry==undefined||entry.path==undefined)return;
        var data={};if(this.bridge.nativeCall("ReadPreset",[entry.path,data,this.menu.presets.isJson(entry.path)])!==false)return;
        this.details={name:entry.name,data:data};var missing=[];
        for(var i=0;i<data.mods.length;i++)if(data.mods[i].loadedIndex==255)missing.push(data.mods[i].name);
        this.details.missing=missing;
        var tints=this.menu.colors.presetTintCount(data);var notes=[];
        if(missing.length>0)notes.push("Missing mods: "+missing.join(", "));
        if(tints>15)notes.push(tints+" face tints (Skyrim shows 15)");
        this.menu.status(notes.join("   |   "));
    }
    function showDetails()
    {
        var d=this.details;if(d==undefined){this.menu.status("Select a preset first");return;}
        var data=d.data;var rows=[];var i;
        rows.push({name:"Mods",display:data.mods.length+(d.missing.length>0?" ("+d.missing.length+" missing)":""),disabled:true});
        for(i=0;i<data.mods.length;i++)rows.push({name:"   "+data.mods[i].name,display:data.mods[i].loadedIndex==255?"MISSING":"",disabled:true});
        rows.push({name:"Head parts",display:data.headParts.length,disabled:true});
        for(i=0;i<data.headParts.length;i++)rows.push({name:"   "+data.headParts[i],disabled:true});
        rows.push({name:"Colors",disabled:true});
        if(data.hair!=undefined)rows.push({name:"   "+data.hair.name,display:this.menu.colors.hex(0xFF000000|data.hair.value),disabled:true});
        for(i=0;i<data.tints.length;i++){var t=data.tints[i];if((t.color>>>24)>0){var tex=String(t.texture).split("\\").join("/");rows.push({name:"   "+tex.substr(tex.lastIndexOf("/")+1),display:this.menu.colors.hex(t.color),disabled:true});}}
        rows.push({name:"Sliders",disabled:true});
        if(data.weight!=undefined)rows.push({name:"   "+data.weight.name,display:openracemenu.Widgets.number(data.weight.value),disabled:true});
        for(i=0;i<data.morphs.length;i++)if(data.morphs[i].name)rows.push({name:"   "+data.morphs[i].name,display:openracemenu.Widgets.number(data.morphs[i].value),disabled:true});
        this.menu.showList(d.name,rows,this,"noop",d.missing.length>0?"Missing mods: "+d.missing.join(", "):"");
    }
    function noop(){}
    // openrm.ini [Presets]: list columns and sort, saved when changed in the options dropdown.
    function columns()
    {
        var s=this.bridge.api.plugins.OpenRaceMenuPreviews.Settings;
        return {showDate:s.presetShowDate==true,showSize:s.presetShowSize==true,sortBy:s.presetSortBy,dateFormat:s.presetDateFormat};
    }
    function onPresetOption(key,value)
    {
        var s=this.bridge.api.plugins.OpenRaceMenuPreviews.Settings;
        if(s!=undefined){if(key=="bShowDate")s.presetShowDate=value=="1";else if(key=="bShowSize")s.presetShowSize=value=="1";else if(key=="sSortBy")s.presetSortBy=value;}
        this.api("SaveSetting",["Presets",key,value]);
    }
    function onPresetDetails(){this.menu.presetDetails();}
    function settingsOpen(){return this.view!=undefined&&this.view.settingsOpen();}
    function stick(x,y){return this.view!=undefined&&this.view.stick(x,y)==true;}
    function resetView(){if(this.view!=undefined)this.view.resetView();}
    function onPresetPreview(entry,generation)
    {
        this.readDetails(entry);
        this.menu.root.ormPresetContextReply=undefined;this.menu.root.ormPresetImageReply=undefined;
        this.contextToken=generation;this.imageToken=undefined;this.deadline=getTimer()+30000;
        if(!this.api("DescribePreset",[entry.path,generation])){this.contextToken=undefined;this.view.failed(generation,"Independent preset previews require the updated preview plugin");}
    }
    function onPresetCancel(){
        this.api("CancelPresetPreview",[]);this.contextToken=this.imageToken=undefined;
        this.menu.root.ormPresetContextReply=undefined;this.menu.root.ormPresetImageReply=undefined;
    }
    function onPresetContext(entry,context,generation)
    {
        this.menu.root.ormPresetImageReply=undefined;this.imageToken=generation;this.contextToken=undefined;this.deadline=getTimer()+30000;
        if(!this.api("RenderPresetPreview",[entry.path,context.race,context.sex,generation])){this.imageToken=undefined;this.view.failed(generation,"Independent preset renderer unavailable");}
        else this.view.sendView();
    }
    function onPresetView(token,mode,yaw,pitch,panX,panY,zoom){if(this.onPresetInteractive())this.api("SetPresetPreviewView",[token,mode,yaw,pitch,panX,panY,zoom]);}
    function tick()
    {
        if(this.menu.mode!=1||this.menu.disposed){this.close();return;}
        var root=this.menu.root;var reply=root.ormPresetContextReply;
        if(!this.onPresetInteractive())this.view.endView();
        var viewError=root.ormPresetViewError;if(viewError!=undefined){root.ormPresetViewError=undefined;if(viewError.token==this.view.generation)this.view.failed(viewError.token,viewError.error);}
        if(this.contextToken!=undefined&&reply.token==this.contextToken){
            this.contextToken=undefined;root.ormPresetContextReply=undefined;
            this.view.setContexts(reply.token,reply.contexts,reply.error,reply.inferred,reply.warning);
        }
        reply=root.ormPresetImageReply;
        if(this.imageToken!=undefined&&reply.token==this.imageToken){
            this.imageToken=undefined;root.ormPresetImageReply=undefined;
            if(reply.error!="")this.view.failed(reply.token,reply.error);else this.view.image(reply.token,reply.url,reply.warning);
        }
        this.prefetch();
        if((this.contextToken!=undefined||this.imageToken!=undefined)&&getTimer()>this.deadline){
            this.api("ClosePresetPreview",[]);this.view.failed(this.view.generation,"Preview timed out. Refresh to try again.");this.contextToken=this.imageToken=undefined;
        }
    }
    // While no preview is requested, ask the plugin to build the presets around the
    // shown one (or the first visible ones) into its scene cache. It starts only after
    // the user has been idle briefly; any hover or click takes priority.
    function prefetch()
    {
        var v=this.view;if(v==undefined||!v.ready||this.contextToken!=undefined||this.imageToken!=undefined)return;
        var rows=v.rows;var at=-1;
        if(v.target!=undefined)for(var i=0;i<rows.length;i++)if(rows[i].path==v.target.path){at=i;break;}
        var order=at<0?[v.offset,v.offset+1,v.offset+2,v.offset+3]:[at+1,at-1,at+2,at+3];
        var paths=[];
        for(var k=0;k<order.length;k++){var e=rows[order[k]];if(e!=undefined&&!e.directory&&String(e.path).substr(-6).toLowerCase()==".jslot")paths.push(e.path);}
        var key=paths.join("|");if(key==this.prefetchKey)return;
        this.prefetchKey=key;this.api("PrefetchPresetPreviews",[paths]);
    }
    function onPresetApply(entry,context){
        if(!this.onPresetInteractive())return;
        // Legacy binary slots have no independent context decoder. Preserve
        // their existing loader and state that exception in the confirmation.
        if(context==undefined&&String(entry.path).substr(-5).toLowerCase()==".slot"){
            context=this.menu.presets.application.playerContext();if(context!=undefined)context.label="Current race / sex (legacy .slot)";
        }
        if(context==undefined){this.menu.status("Wait for the preset's race and sex to load");return;}
        var request={file:entry,context:{race:context.race,sex:context.sex,label:context.label}};
        this.menu.confirm("Load preset?",entry.name+"\n"+context.label+"\n\nReplaces your appearance, race and sex.",this.menu.presets.application,"begin",request);
    }
    function onPresetRefresh(){
        this.api("RefreshPresetPreviews",[]);this.contextToken=this.imageToken=undefined;this.prefetchKey=undefined;
        this.menu.root.ormPresetContextReply=undefined;this.menu.root.ormPresetImageReply=undefined;
        ++this.view.generation;this.view.clearImage();this.view.target=undefined;this.view.message("Select a preset to preview");this.clip.startIndex(this);
    }
    function onPresetSave(){
        this.menu.presets.path=this.view.folder==undefined||this.view.folder==""?"Data/SKSE/Plugins/CharGen/Presets":this.view.folder;
        this.menu.presets.browse();this.menu.inputDialog("Save preset",this.menu.model.playerName,this.menu.presets,"saveNamed");
    }
    function onPresetBack(){this.menu.setMode(0);}
    function scroll(delta){if(this.view!=undefined)this.view.scroll(delta);}
    function wheel(delta){if(this.view!=undefined)this.view.wheel(delta);}
    function overPreview(){return this.view!=undefined&&this.view.overPreview();}
    function zoom(delta){if(this.view!=undefined)this.view.zoomView(delta);}
    function navigate(delta){if(this.view!=undefined)this.view.navigate(delta);}
    function activate(){if(this.view!=undefined)this.view.choose(this.view.rows[this.view.cursor]);}
    function search(){if(this.view!=undefined)Selection.setFocus(this.view.ui.search);}
    function editing(){return this.view!=undefined&&this.view.editing();}
    function close()
    {
        ++this.token;clearInterval(this.timeout);clearInterval(this.poll);this.timeout=this.poll=undefined;
        this.contextToken=this.imageToken=undefined;this.prefetchKey=undefined;
        this.menu.root.ormPresetContextReply=undefined;this.menu.root.ormPresetImageReply=undefined;
        this.menu.root.ormPresetViewError=undefined;
        if(this.clip!=undefined)this.clip.stopIndex();if(this.view!=undefined)this.view.dispose();
        if(this.loader!=undefined){this.loader.removeListener(this.listener);this.loader.unloadClip(this.menu.ui.detailHost.content);}
        this.api("ClosePresetPreview",[]);
        this.clip=this.view=this.loader=undefined;this.menu.ui.detailHost._visible=false;
    }
}
