class openracemenu.Presets
{
    var menu;var bridge;var path;var files;var offset;var selected;var preview;
    var browserPath;var browserBase;var patterns;var fileScope;var fileMethod;
    var slot;var sync;var syncTimer;
    var application;var paintToken;
    function Presets(owner){this.menu=owner;this.bridge=owner.bridge;this.path="Data/SKSE/Plugins/CharGen/Presets";this.files=[];this.offset=0;this.selected=0;this.paintToken=0;this.application=new openracemenu.PresetApply(owner);}
    function browse()
    {
        this.files=this.bridge.nativeCall("GetExternalFiles",[this.path,["*.jslot","*.slot"]]);if(this.files==undefined)this.files=[];
        this.files.sortOn("name",Array.CASEINSENSITIVE);this.offset=0;this.selected=0;this.preview=undefined;
    }
    function render()
    {
        if(this.menu.mode==1)return;
        openracemenu.Widgets.title(this.menu.ui.settings.title,"Presets");
        for(var i=0;i<this.files.length;i++)this.files[i].display=this.files[i].directory?"Folder":Math.ceil(this.files[i].size/1024)+" KB";
        openracemenu.Widgets.list(this.menu.ui.settings,this.files,this.offset,20,this.menu.focusPanel==0?this.selected:-1,this,"selectFile");
        this.menu.ui.details.search._visible=false;openracemenu.Widgets.text(this.menu.ui.details.title,"Preset details");
        var rows=[{name:"Save new preset",action:"save",disabled:!this.bridge.available("SavePreset")},{name:"Refresh files",action:"refresh"}];
        if(this.path!="Data/SKSE/Plugins/CharGen/Presets")rows.push({name:"Parent folder",action:"parent"});
        if(this.files[this.selected]!=undefined&&!this.files[this.selected].directory)rows.push({name:"Load selected preset",action:"load",disabled:this.preview==undefined});
        if(this.preview!=undefined){rows.push({name:"Weight",display:this.preview.weight,disabled:true});
            if(this.preview.mods!=undefined)rows.push({name:"Source plugins",display:this.preview.mods.length,action:"mods"});
            if(this.preview.headParts!=undefined)rows.push({name:"Head parts",display:this.preview.headParts.length,action:"parts"});
            if(this.preview.morphs!=undefined)rows.push({name:"Morph values",display:this.preview.morphs.length,action:"morphs"});}
        this.menu.detailOffset=Math.min(this.menu.detailOffset,rows.length-1);
        openracemenu.Widgets.list(this.menu.ui.details,rows,0,13,this.menu.focusPanel==1?this.menu.detailOffset:-1,this,"action");
    }
    function selectFile(file)
    {
        if(file==undefined)return;
        if(file.directory){this.path=this.normalize(file.path);this.browse();this.render();return;}
        for(var i=0;i<this.files.length;i++)if(this.files[i]==file)this.selected=i;
        var data={};var error=this.bridge.nativeCall("ReadPreset",[file.path,data,this.isJson(file.path)]);
        if(error===false){this.preview=data;this.menu.status(file.name);}else{this.preview=undefined;this.menu.status("This preset could not be read");}
        this.render();
    }
    function isJson(name){return name.substr(name.length-6).toLowerCase()==".jslot";}
    function validName(name)
    {
        if(name.length==0||name.length>120||name=="."||name=="..")return false;
        var base=name.split(".")[0].toUpperCase();var devices=["CON","PRN","AUX","NUL","COM1","COM2","COM3","COM4","COM5","COM6","COM7","COM8","COM9","LPT1","LPT2","LPT3","LPT4","LPT5","LPT6","LPT7","LPT8","LPT9"];
        for(var d=0;d<devices.length;d++)if(base==devices[d])return false;
        var forbidden="\\/:*?\"<>|";
        for(var i=0;i<name.length;i++)if(forbidden.indexOf(name.charAt(i))>=0||name.charCodeAt(i)<32)return false;
        return name.charAt(name.length-1)!="."&&name.charAt(name.length-1)!=" ";
    }
    function action(d)
    {
        if(d.action=="save")this.menu.inputDialog("Save preset",this.menu.model.playerName,this,"saveNamed");
        else if(d.action=="refresh"){this.browse();this.render();}
        else if(d.action=="parent"){this.path=this.parentPath(this.path);this.browse();this.render();}
        else if(d.action=="load")this.menu.confirm("Load preset?",this.files[this.selected].name+" replaces the current appearance.",this,"loadFile",this.files[this.selected]);
        else if(d.action=="mods")this.showPreview("Source plugins",this.preview.mods);
        else if(d.action=="parts")this.showPreview("Head parts",this.preview.headParts);
        else if(d.action=="morphs")this.showPreview("Morphs",this.preview.morphs);
    }
    function showPreview(title,items)
    {
        var rows=[];for(var i=0;i<items.length;i++){var d=items[i];rows.push({name:typeof d=="string"?d:d.name,display:d.value==undefined?d.index:d.value,disabled:true});}
        this.menu.showList(title,rows,this,"noop","");
    }
    function noop(){}
    function normalize(path){return path.split("\\").join("/");}
    function parentPath(path){return path.substr(0,path.lastIndexOf("/"));}
    // File picker for other tabs: folders first, starting at and never leaving base.
    // The picked file goes to scope[method].
    function chooseFile(title,base,patterns,scope,method)
    {
        this.browserBase=base;this.browserPath=base;this.patterns=patterns;this.fileScope=scope;this.fileMethod=method;
        this.listFiles(title);
    }
    function listFiles(title)
    {
        var found=this.bridge.nativeCall("GetExternalFiles",[this.browserPath,this.patterns]);if(found==undefined)found=[];
        found.sortOn("name",Array.CASEINSENSITIVE);
        var folders=[];var rows=[];
        for(var i=0;i<found.length;i++){var f=found[i];if(f.name=="."||f.name=="..")continue;
            var row={name:f.name,display:f.directory?"Folder":Math.ceil(f.size/1024)+" KB",path:f.path,directory:f.directory,title:title};
            if(f.directory)folders.push(row);else rows.push(row);}
        rows=folders.concat(rows);
        if(this.browserPath!=this.browserBase)rows.unshift({name:"Parent folder",path:this.parentPath(this.browserPath),directory:true,title:title});
        this.menu.showList(title,rows,this,"pickFile",this.browserPath);
    }
    function pickFile(file)
    {
        if(file.directory){this.browserPath=this.normalize(file.path);this.listFiles(file.title);return;}
        this.menu.closeDialog(true);this.fileScope[this.fileMethod](file);
    }
    function saveNamed(name)
    {
        if(!this.validName(name)){this.menu.status("Use a filename without path separators");return;}
        if(!this.isJson(name))name+=".jslot";
        for(var i=0;i<this.files.length;i++)if(this.files[i].name.toLowerCase()==name.toLowerCase()) {this.menu.confirm("Overwrite preset?",name+" already exists.",this,"saveFile",this.path+"/"+name);return;}
        this.saveFile(this.path+"/"+name);
    }
    function saveFile(file)
    {
        if(this.sync!=undefined){this.menu.status("Wait for the preset to finish loading");return;}
        this.menu.flush();var error=this.bridge.nativeCall("SavePreset",[file,true]);
        this.menu.status(error===false?"Preset saved":"Preset could not be saved");this.browse();this.render();
        if(this.menu.mode==1&&this.menu.presetBrowser.view!=undefined)this.menu.presetBrowser.onPresetRefresh();
    }
    // RaceMenu.onLoadPreset / ReloadSliders: SKEE's Scaleform LoadPreset applies
    // the preset to the player, RequestTintSave lets RaceMenu's scripts save the
    // imported colours, ReloadSliders follows after 500 ms, then RequestTintLoad
    // and the hair colour restore them. No OpenRaceMenu native loader is involved.
    function loadFile(file)
    {
        if(this.sync!=undefined){this.menu.status("Wait for the preset to finish loading");return;}
        this.menu.flush();this.menu.colors.clearTextureColors();this.menu.sculpt.leave();
        var data={};var error=this.bridge.nativeCall("LoadPreset",[file.path,data,this.isJson(file.path)]);
        if(error!==false){this.menu.status("Failed to load preset from "+file.name);return;}
        this.trace("loaded "+file.path+"; saving tints before slider reload");
        this.bridge.event("RSM_RequestTintSave","",0);
        this.sync={name:file.name,data:data};
        this.menu.modal={kind:"applying"};this.menu.ui.dialog._visible=false;this.menu.status("Applying "+file.name+"...");
        this.syncTimer=setInterval(this,"reloadSliders",500);
    }
    function trace(message){if(typeof this.bridge.api.Log=="function")this.bridge.api.Log("OpenRaceMenu preset: "+message);}
    function reloadSliders()
    {
        clearInterval(this.syncTimer);this.syncTimer=undefined;
        var s=this.sync;if(s==undefined)return;
        this.bridge.nativeCall("ReloadSliders",[]);
        this.bridge.event("RSM_RequestTintLoad","",0);
        // RaceMenu.SendPlayerTint(hair) plus exact-zero masks, which LoadTints skips.
        this.menu.colors.applyPreset(s.data);
        // A preset loaded from the browser returns to the sliders.
        this.cancelSync();if(this.menu.mode==1)this.menu.setMode(0);this.menu.status("Loaded preset from "+s.name);
        var tints=this.menu.colors.presetTintCount(s.data);
        if(tints>15)this.menu.notice("Too many tints","This preset uses "+tints+" face tints, but Skyrim shows at most 15 at once. Only the first 15 are visible; set unwanted tints to opacity 0 in Colors & overlays.");
        this.menu.publishReadiness();
    }
    // Retained hooks: the RaceMenu flow needs no slider or tint gating.
    function slidersReloaded(){}
    function tintsReceived(group){}
    function cancelSync(){
        clearInterval(this.syncTimer);this.syncTimer=undefined;this.sync=undefined;
        if(this.menu.modal.kind=="applying"&&this.application.pending==undefined){this.menu.modal=undefined;this.menu.bottomHints();}
    }
}