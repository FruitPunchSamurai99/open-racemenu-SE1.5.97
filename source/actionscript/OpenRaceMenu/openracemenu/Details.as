// Host adapter. The separate movie only knows items, filters and callbacks.
// Two sources: head parts of a slider, and the textures of a paint / tint slot.
class openracemenu.Details
{
    var menu;var bridge;var sliderKey;var original;var selected;var items;var loader;var listener;var token;var timeout;var view;
    var queue;var timer;var work;var lookupToken;var visible;var context;var tags;var kind;var tint;var originalTexture;var title;var tintType;
    function Details(owner){this.menu=owner;this.bridge=owner.bridge;this.token=0;this.lookupToken=0;}
    function slider(){for(var i=0;i<this.menu.model.sliders.length;i++)if(this.menu.model.sliders[i].key==this.sliderKey)return this.menu.model.sliders[i];return undefined;}
    function previewCall(name,args){var api=this.bridge.api.plugins.OpenRaceMenuPreviews;if(typeof api[name]!="function")return undefined;return api[name].apply(api,args);}
    function signature(data)
    {
        var fields=[];for(var i=0;i<data.parts.length;i++){var p=data.parts[i];fields.push(p.index+":"+p.name+":"+p.source);}
        return fields.join("|");
    }
    function open(s)
    {
        if(s==undefined||s.addon)return;
        if(this.menu.colors.browsableMask(s)){this.openMask(s);return;}
        this.menu.endSliderDrag();this.menu.flush();
        var data=this.bridge.partData(s);
        if(data.parts.length==undefined||data.parts.length==0){this.menu.status("No head parts available for this slider");return;}
        if(this.menu.modal!=undefined)this.menu.closeDialog();
        this.kind="part";this.title=s.name;
        this.sliderKey=s.key;this.original=s.value;this.selected=s.value;this.items=[];this.tags=data.tags;
        // Metadata lookup does not apply a head part. IDs come from the native
        // catalog, not the filtered row or page index.
        this.context={generation:this.menu.model.generation,signature:this.signature(data)};
        for(var p=0;p<data.parts.length;p++){
            var d=data.parts[p];var form=d.formId;
            if(form==undefined)form=this.bridge.nativeCall("GetSliderData",[s.id,d.index]).formId;
            this.items.push({name:openracemenu.Widgets.plain(d.name),index:d.index,source:d.source==undefined?"Unknown plugin":d.source,tags:d.tags,cache:{formId:form}});
        }
        this.load();
    }
    // Textures of a paint or tint slot ({name, path} as RaceMenu registered them). The
    // folder of a texture stands in for its mod; face tint masks are shown uncropped.
    function openTextures(tint,list)
    {
        if(tint==undefined)return;
        if(list==undefined||list.length==0){this.menu.status("No textures registered for this slot");return;}
        this.menu.endSliderDrag();this.menu.flush();
        if(this.menu.modal!=undefined)this.menu.closeDialog();
        this.kind="texture";this.tint=tint;this.tintType=tint.type;this.title=tint.name;this.originalTexture=tint.texture;this.items=[];this.tags=[];this.selected=-1;
        for(var i=0;i<list.length;i++){
            var path=String(list[i].path);
            this.items.push({name:openracemenu.Widgets.plain(list[i].name),index:i,source:this.folder(path),tags:[],cache:{path:path}});
            if(path.toLowerCase()==String(tint.texture).toLowerCase())this.selected=i;
        }
        // "default" (no paint) leads the list, like "None" for masks; RaceMenu registers it last.
        var plain=[];var rest=[];
        for(var k=0;k<this.items.length;k++){var it=this.items[k];var file=it.cache.path.toLowerCase();(it.name.toLowerCase()=="default"||file.substr(file.length-12)=="\\default.dds"||file.substr(file.length-12)=="/default.dds"?plain:rest).push(it);}
        this.items=plain.concat(rest);
        this.original=this.selected;this.context=undefined;
        this.load();
    }
    function folder(path){var parts=String(path).split("/").join("\\").split("\\");return parts.length>1?parts[parts.length-2]:"Textures";}
    // The race's masks of a mask slider (War Paint, Dirt ...), in slider order, at most as
    // many as the slider has values.
    function masks(s)
    {
        var api=this.bridge.api.plugins.OpenRaceMenuPreviews;if(s==undefined||typeof api.TintMasks!="function")return [];
        var type=this.menu.colors.maskType(s);if(type==undefined)return [];
        var list=api.TintMasks(type);if(list==undefined||list.length==0)return [];
        var count=Math.max(0,Math.round(s.max)+1);return list.length>count?list.slice(0,count):list;
    }
    // A mask slider: each mask is a slider value, applied like a head part (-1 is none).
    function openMask(s)
    {
        var list=this.masks(s);
        if(list.length==0){this.menu.status("No textures available for this slider");return;}
        this.menu.endSliderDrag();this.menu.flush();
        if(this.menu.modal!=undefined)this.menu.closeDialog();
        this.kind="mask";this.title=s.name;this.sliderKey=s.key;this.tintType=this.menu.colors.maskType(s);this.original=s.value;this.selected=s.value;this.tags=[];
        this.context={generation:this.menu.model.generation};
        this.items=[{name:"None",index:-1,source:"Skyrim",tags:[],cache:{path:""}}];
        for(var i=0;i<list.length;i++){
            var parts=String(list[i]).split("/").join("\\").split("\\");var file=parts[parts.length-1];var dot=file.lastIndexOf(".");
            this.items.push({name:dot>0?file.substr(0,dot):file,index:i,source:this.folder(list[i]),tags:[],cache:{path:String(list[i])}});
        }
        this.load();
    }
    function load()
    {
        this.menu.modal={kind:"details"};Selection.setFocus(null);this.bridge.textInput(false);this.menu.bottomHints();this.menu.sound("UIMenuBladeOpenSD");
        this.menu.ui.settings._visible=false;this.menu.ui.navigation._visible=false;this.menu.ui.details._visible=false;this.menu.ui.dialog._visible=false;
        this.menu.ui.detailHost._visible=true;this.menu.status("Loading details...");
        var generation=++this.token;this.listener={owner:this,token:generation};
        this.listener.onLoadInit=function(clip){this.owner.loaded(clip,this.token);};
        this.listener.onLoadError=function(clip,error){this.owner.failed(this.token,error);};
        this.loader=new MovieClipLoader();this.loader.addListener(this.listener);
        this.timeout=setInterval(this,"failed",5000,generation,"Load timed out");
        if(!this.loader.loadClip("openrm/details.swf",this.menu.ui.detailHost.content))this.failed(generation,"Invalid target");
    }
    function loaded(clip,generation)
    {
        if(generation!=this.token||this.menu.modal.kind!="details"||this.menu.disposed)return;
        if(typeof clip.initialize!="function"){this.failed(generation,"Missing entry point");return;}
        clearInterval(this.timeout);this.timeout=undefined;clip._lockroot=true;clip._x=0;clip._y=0;
        this.view=clip.Details;clip.initialize({title:this.title,items:this.items,tags:this.tags,selected:this.selected},this);this.menu.status("");
    }
    function failed(generation,reason){if(generation!=this.token||this.menu.modal.kind!="details")return;this.menu.closeDialog();this.menu.status("Could not load openrm/details.swf ("+reason+")");}
    function applyPart(index,restore)
    {
        if(this.kind=="mask"){
            var mask=this.slider();if(mask==undefined||this.context.generation!=this.menu.model.generation)return false;
            if(mask.value!=index){this.menu.changeSlider(mask,index);this.menu.flush();}return true;
        }
        if(this.kind=="texture"){
            var path=index==this.original?this.originalTexture:undefined;
            for(var t=0;t<this.items.length;t++)if(this.items[t].index==index)path=this.items[t].cache.path;
            if(path==undefined||!this.menu.colors.editable(this.tint))return false;
            if(String(this.tint.texture)!=path)this.menu.colors.applyTexture(this.tint,path);return true;
        }
        var s=this.slider();if(s==undefined)return false;
        if(this.context.generation!=this.menu.model.generation)return false;
        var current=this.bridge.partData(s);
        if(current.parts==undefined||this.signature(current)!=this.context.signature)return false;
        var chosen;for(var i=0;i<this.items.length;i++)if(this.items[i].index==index)chosen=this.items[i];
        if(chosen==undefined&&!(restore&&index==this.original))return false;
        if(chosen.cache.formId!=undefined){var info=this.bridge.nativeCall("GetSliderData",[s.id,index]);if(info.formId!=chosen.cache.formId)return false;}
        if(s.value!=index){this.menu.changeSlider(s,index);this.menu.flush();}return true;
    }
    function onDetailPreview(item)
    {
        if(this.menu.modal.kind!="details")return;
        if(!this.applyPart(item.index,false)){this.view.message(this.kind=="texture"?"Slot unavailable":"Character changed; reopen details for compatible styles");return;}
        this.selected=item.index;this.view.setSelected(this.selected);
        this.view.message(this.kind=="part"?"Live preview  |  PgUp / PgDn: zoom":"Live preview  |  Apply to keep");

    }
    function onDetailOriginal(){if(this.applyPart(this.original,true)){this.selected=this.original;this.view.setSelected(this.selected);this.view.message("Original selection");}}
    function onDetailApply(){if(!this.applyPart(this.selected,this.selected==this.original)){this.view.message("Character changed; reopen details for compatible styles");return;}this.stopLookup();this.menu.closeDialog(true);}
    function onDetailCancel(){this.menu.closeDialog();}
    function onDetailTextInput(enabled){this.bridge.textInput(enabled);}
    // Hovered / selected part in the bottom-right status box: "Plugin (Part)".
    function onDetailDescribe(item){this.menu.status(item==undefined?"":item.source+" ("+item.name+")");}
    function onDetailFiltersChanged(){this.menu.bottomHints();}
    // Pure cache consumer: scrolling/filtering never changes the actor and
    // never requests a render. The native worker starts once at DataLoaded.
    function onDetailPage(visible)
    {
        if(this.kind!="part"){this.pageTextures(visible);return;}
        this.stopLookup();this.visible=visible;this.queue=[];var ids=[];
        for(var i=0;i<visible.length;i++){
            if(visible[i].cache.formId==undefined){visible[i].cache.state="No preview";continue;}
            ids.push(visible[i].cache.formId);if(visible[i].cache.url==undefined)this.queue.push(visible[i]);
        }
        this.previewCall("SetPreviewWindow",[ids]);
        if(this.view.picking())return;
        if(this.menu.root.ormThumbVersion!=4||typeof this.bridge.api.plugins.OpenRaceMenuPreviews.SetPreviewWindow!="function"){
            for(var i=0;i<visible.length;i++)visible[i].cache.state="No preview";
            this.queue=[];this.view.updateImages();this.view.tryPage();
            this.view.message("Image previews unavailable  |  Click a style to preview on your character");return;
        }
        this.timer=setInterval(this,"tick",16);this.tick();
    }
    function stopLookup(){clearInterval(this.timer);this.timer=undefined;this.work=undefined;this.queue=[];this.menu.root.ormThumbLookupToken=0;this.menu.root.ormPaintLookupToken=0;}
    // Paint textures: the DLL renders the visible page on its own thread and answers
    // lookups through _root.ormPaintLookupPaths / ormPaintReplies (like head parts).
    function pageTextures(visible)
    {
        this.stopLookup();this.visible=visible;this.queue=[];var window=[];
        for(var i=0;i<visible.length;i++){
            if(visible[i].cache.path==""){visible[i].cache.state="None";continue;}
            window.push(visible[i].cache.path);if(visible[i].cache.url==undefined)this.queue.push(visible[i]);
        }
        if(typeof this.bridge.api.plugins.OpenRaceMenuPreviews.SetPaintWindow!="function"){
            for(var j=0;j<visible.length;j++)visible[j].cache.state="No preview";
            this.queue=[];this.view.updateImages();this.view.tryPage();
            this.view.message("Image previews unavailable  |  Click a texture to preview it on your character");return;
        }
        this.previewCall("SetPaintWindow",[window,this.tintType]);
        this.timer=setInterval(this,"tickTextures",16);this.tickTextures();
    }
    function tickTextures()
    {
        if(this.menu.modal.kind!="details"||this.menu.disposed){this.stopLookup();return;}
        var root=this.menu.root;
        if(this.work!=undefined){
            if(root.ormPaintReplyToken!=this.lookupToken)return;
            for(var b=0;b<this.work.length;b++){
                var item=this.work[b];var reply=root.ormPaintReplies[b];
                if(reply.path!=item.cache.path){item.cache.state="No preview";continue;}
                if(reply.status==1&&reply.url!=""){item.cache.url=reply.url;item.cache.state="Ready";}
                else item.cache.state=reply.status<0?"No preview":"Preparing...";
            }
            this.work=undefined;this.view.updateImages();
            if(this.view.tryPage())return;
        }
        if(this.queue.length==0){
            for(var i=0;i<this.visible.length;i++)if(this.visible[i].cache.state=="Preparing...")this.queue.push(this.visible[i]);
            if(this.queue.length>0)this.view.message("Preparing previews...");
            else{this.stopLookup();this.view.message("Click to preview  |  Apply to keep");return;}
        }
        this.work=[];var paths=[];
        while(this.queue.length>0&&this.work.length<4){var next=this.queue.shift();this.work.push(next);paths.push(next.cache.path);}
        root.ormPaintLookupPaths=paths;root.ormPaintLookupType=this.tintType;root.ormPaintReplyToken=0;root.ormPaintLookupToken=++this.lookupToken;
    }
    // AVM1 Number.toString(radix) does not preserve unsigned 32-bit values.
    // Encode each nibble so both halves of the native 64-bit cache key survive.
    function hex(value){var h="";for(var i=7;i>=0;i--)h+="0123456789abcdef".charAt((value>>>(i*4))&15);return h;}
    function tick()
    {
        if(this.menu.modal.kind!="details"||this.menu.disposed){this.stopLookup();return;}
        var root=this.menu.root;
        if(this.work!=undefined){
            if(root.ormThumbReplyToken!=this.lookupToken)return;
            for(var b=0;b<this.work.length;b++){
                var item=this.work[b];var reply=root.ormThumbReplies[b];
                if(reply.id!=item.cache.formId){item.cache.state="No preview";continue;}
                if(reply.status==1&&reply.url!=""){item.cache.url=reply.url;item.cache.state="Ready";}
                else item.cache.state=reply.status<0?"No preview":"Preparing...";
            }
            this.work=undefined;this.view.updateImages();
            if(this.view.tryPage())return;
        }
        if(this.queue.length==0){
            for(var i=0;i<this.visible.length;i++)if(this.visible[i].cache.state=="Preparing...")this.queue.push(this.visible[i]);
            if(this.queue.length>0)this.view.message("Preparing previews...");
            else{this.stopLookup();this.view.message("Click to preview  |  Apply to keep");return;}
        }
        this.work=[];var ids=[];
        while(this.queue.length>0&&this.work.length<4){var item=this.queue.shift();this.work.push(item);ids.push(item.cache.formId);}
        root.ormThumbLookupIds=ids;root.ormThumbReplyToken=0;root.ormThumbLookupToken=++this.lookupToken;
    }
    function handleInput(details,code){if(this.view.ready)this.view.handleInput(details,code);else if(details.value=="keyDown"&&(code==27||code==9||details.navEquivalent=="tab"||details.navEquivalent=="gamepad_B"))this.onDetailCancel();}
    function close(accepted)
    {
        ++this.token;clearInterval(this.timeout);this.timeout=undefined;this.stopLookup();this.menu.sound("UIMenuBladeCloseSD");
        this.applyPart(accepted?this.selected:this.original,true);this.view.dispose();this.view=undefined;this.previewCall(this.kind=="part"?"SetPreviewWindow":"SetPaintWindow",[[]]);
        this.loader.removeListener(this.listener);this.loader.unloadClip(this.menu.ui.detailHost.content);this.loader=undefined;
        this.menu.ui.detailHost._visible=false;this.menu.ui.settings._visible=this.menu.mode!=3;this.menu.ui.details._visible=false;
        this.menu.refresh();
    }
}
