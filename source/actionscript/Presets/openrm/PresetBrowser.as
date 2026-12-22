// Presentation only. Hover sends an identity to the host; it never loads a
// preset on an actor. All artwork, image slots and states are authored symbols.
class openrm.PresetBrowser
{
    var root;var ui;var owner;var ready;var entries;var rows;var expanded;var query;var offset;var cursor;var keyboard;
    var selected;var displayed;var generation;var timer;var contexts;var contextIndex;var loaders;var pending;var target;var indexing;var choices;var contextProblem;var folder;
    var columns;var children;var settingsCursor;
    var camera;var stickX;var stickY;var stickTimer;var gesture;var pointer;var mouseListener;var zoomTimer;var zoomMotion;var applyRequested;
    function PresetBrowser(movie){this.root=movie;this.ui=movie.view;this.generation=0;this.loaders=[];}
    function text(field,value){field.textAutoSize="shrink";this.write(field,value);}
    // Columns take the width of their text. A hidden column is 0 wide: "shrink" would fit the text to that.
    function column(field,value){field.textAutoSize="none";this.write(field,value);}
    function write(field,value){if(value==undefined)value="";// Skyrim translator lookup of "$<text>"; English stays when no entry exists.
        value=String(value);if(field.SetText==undefined&&value!=""&&value.charAt(0)!="$"&&value.indexOf("\n")<0&&isNaN(Number(value))){var key=value=="Name"||value=="Off"||value=="Options"||value=="Race"||value=="Weight"||value=="Ready Weapon"||value=="Shout"?"ORM_"+value:value;field.text="$"+key;if(field.text!="$"+key&&String(field.text).charAt(0)!="$")return;}if(field.SetText!=undefined)field.SetText(String(value==undefined?"":value));else field.text=String(value==undefined?"":value);}
    function bind(clip,label,method,data)
    {
        clip.label._width=clip._width-16;
        this.text(clip.label,label);clip.owner=this;clip.method=method;clip.data=data;clip.chosen=false;clip.useHandCursor=false;
        var indicator=clip.selection.indicator;if(indicator!=undefined){indicator._width=clip.label.textWidth+25;indicator._x=clip.label._x+clip.label._width/2;}
        clip.onRelease=function(){if(this.owner.interactive())this.owner[this.method](this.data);};
        clip.onRollOver=function(){if(this.owner.interactive())this.gotoAndStop("Selected");};
        clip.onRollOut=function(){this.gotoAndStop(this.chosen?"Selected":"Default");};
    }
    // The race / sex switch sits right-aligned in the title row: its selection marker
    // follows the visible (right-aligned) text, not the field centre.
    function alignContext(){var c=this.ui.context;var label=c.label;var ind=c.selection.indicator;if(ind==undefined)return;ind._width=label.textWidth+25;ind._x=label._x+label._width-label.textWidth/2-2;}
    // The list fills the full-height column: 21 rows (row0..row20).
    // SkyUI settings button beside the search bar; its dropdown holds Refresh.
    var settingsListener;
    function setupSettings()
    {
        var button=this.ui.filterButton;var menu=this.ui.filterMenu;if(button==undefined||menu==undefined)return;
        button.owner=this;button.useHandCursor=false;button.gotoAndStop("up");
        button.onRollOver=function(){this.gotoAndStop("over");};button.onRollOut=function(){this.gotoAndStop("up");};
        button.onPress=function(){this.gotoAndStop("down");};button.onReleaseOutside=function(){this.gotoAndStop("up");};
        button.onRelease=function(){this.gotoAndStop("over");var o=this.owner;if(o.interactive())o.toggleSettings();};
        menu._visible=false;var width=openrm.Layout.dropdown(menu,5,false);
        for(var k=0;k<5;k++){
            var row=menu["row"+k];row._visible=true;openrm.Layout.dropdownRow(row,width);row.index=k;
            row.selectIndicator._visible=false;row.owner=this;row.useHandCursor=false;
            row.onRollOver=function(){this.owner.settingsCursor=this.index;this.owner.renderSettings();};
            row.onRollOut=function(){this.selectIndicator._visible=false;};
            row.onRelease=function(){this.owner.settingsAction(this.index);};
        }
        this.renderSettings();
        this.settingsListener={owner:this,onMouseDown:function(){var b=this.owner;var m=b.ui.filterMenu;
            if(m._visible&&!m.hitTest(_root._xmouse,_root._ymouse,true)&&!b.ui.filterButton.hitTest(_root._xmouse,_root._ymouse,true))b.closeSettings();}};
        Mouse.addListener(this.settingsListener);
    }
    function toggleSettings(){if(this.ui.filterMenu._visible)this.closeSettings();else{this.openSettings();this.settingsCursor=-1;this.renderSettings();}}
    function openSettings(){this.settingsCursor=0;this.renderSettings();this.ui.filterMenu._visible=true;}
    function closeSettings(){this.ui.filterMenu._visible=false;}
    function settingsOpen(){return this.ui.filterMenu._visible==true;}
    function renderSettings()
    {
        var menu=this.ui.filterMenu;var c=this.columns;var sorts={name:"Sort: name",date:"Sort: date",size:"Sort: size"};
        var labels=["Preset details",sorts[c.sortBy],"Date modified","Size","Refresh previews"];
        for(var k=0;k<5;k++){var row=menu["row"+k];this.text(row.textField,labels[k]);
            row.gotoAndStop((k==2&&c.showDate)||(k==3&&c.showSize)?"on":"off");row.selectIndicator._visible=k==this.settingsCursor;}
    }
    // Controller / keyboard inside the open dropdown.
    function settingsNavigate(delta){this.settingsCursor=this.settingsCursor<0&&delta<0?4:(this.settingsCursor+delta+5)%5;this.renderSettings();}
    function settingsAction(index)
    {
        if(!this.interactive())return;var c=this.columns;
        if(index==0){this.closeSettings();this.owner.onPresetDetails();return;}
        if(index==4){this.closeSettings();this.refresh();return;}
        // Sort: name -> date (newest first) -> size (largest first); the list keeps its folders.
        if(index==1){c.sortBy=c.sortBy=="name"?"date":c.sortBy=="date"?"size":"name";this.owner.onPresetOption("sSortBy",c.sortBy);}
        else if(index==2){c.showDate=!c.showDate;this.owner.onPresetOption("bShowDate",c.showDate?"1":"0");}
        else {c.showSize=!c.showSize;this.owner.onPresetOption("bShowSize",c.showSize?"1":"0");}
        this.settingsCursor=index;this.renderSettings();this.filter();
    }
    function interactive(){return this.ready&&this.owner.onPresetInteractive();}
    function initialize(options,host)
    {
        var c=options.columns;this.columns={showDate:c.showDate==true,showSize:c.showSize==true,sortBy:c.sortBy=="date"||c.sortBy=="size"?c.sortBy:"name",dateFormat:c.dateFormat==undefined||c.dateFormat==""?"YYYY/MM/DD":String(c.dateFormat)};
        this.owner=host;this.entries=[];this.rows=[];this.expanded={};this.choices={};this.query="";this.offset=0;this.cursor=0;this.contexts=[];this.contextIndex=-1;this.ready=true;
        // Wide screens: the list docks left with its host, the preview docks right.
        if(options.wide>0)openrm.Layout.shift(this.ui,["previewBackground","name","context","image0","image1","message","viewport","resetView","spinner"],options.wide);
        // Refresh lives in the settings dropdown; Save new is F5 in the bottom bar.
        this.setupSettings();
        openrm.Layout.capitals(this.ui.title);openrm.Layout.applyCapitals(this.ui.title);

        this.bind(this.ui.context,"Choose race / sex","cycleContext");
        // Always retain the complete actor; the initial camera frames its head.
        this.camera=this.defaultCamera();
        this.bind(this.ui.resetView,"Reset view","resetView");
        var input=this.ui.viewport;input.owner=this;input.useHandCursor=false;input.tabEnabled=false;
        input.onPress=function(controllerIdx,keyboardOrMouse,button){if(button==undefined||button==0)this.owner.beginView();};
        input.onRelease=input.onReleaseOutside=function(){this.owner.endView(true);};
        this.mouseListener={owner:this,onMouseMove:function(){this.owner.moveView();},onMouseUp:function(){this.owner.endView(true);}};
        Mouse.addListener(this.mouseListener);this.viewControls();
        this.ui.search.text="";this.ui.search.maxChars=128;this.ui.search.owner=this;
        this.ui.search.onChanged=function(){this.owner.query=this.text;this.owner.offset=0;this.owner.cursor=0;this.owner.filter();};
        this.ui.search.onSetFocus=function(){this.owner.owner.onPresetTextInput(true);this.owner.ui.searchHint._visible=false;};
        this.ui.search.onKillFocus=function(){this.owner.owner.onPresetTextInput(false);this.owner.ui.searchHint._visible=this.text=="";};
        this.ui.image0._visible=false;this.ui.image1._visible=false;this.ui.context._visible=false;
        this.message("Select a preset to preview");this.text(this.ui.name,"");this.setEntries(options.entries,options.indexing);
    }
    function setEntries(entries,indexing)
    {
        this.entries=entries;this.indexing=indexing;
        this.children={};for(var e=0;e<entries.length;e++){var p="/"+entries[e].parent;if(this.children[p]==undefined)this.children[p]=[];this.children[p].push(entries[e]);}
        if(!indexing){
            if(this.selected!=undefined&&this.find(this.selected.path)==undefined)this.selected=undefined;
            if(this.target!=undefined&&this.find(this.target.path)==undefined){++this.generation;this.target=undefined;this.clearImage();this.text(this.ui.name,"");this.text(this.ui.path,"");this.ui.context._visible=false;this.message("Select a preset to preview");}
        }
        this.filter();
    }
    function find(path){for(var i=0;i<this.entries.length;i++)if(this.entries[i].path==path)return this.entries[i];return undefined;}
    function compare(a,b)
    {
        if(a.directory!=b.directory)return a.directory?-1:1;
        var by=a.directory?"name":this.columns.sortBy;var d=0;
        if(by=="date")d=(b.modified||0)-(a.modified||0);else if(by=="size")d=(b.size||0)-(a.size||0);
        if(d!=0)return d<0?-1:1;
        var x=a.relative.toLowerCase();var y=b.relative.toLowerCase();return x<y?-1:x>y?1:0;
    }
    function addTree(parent)
    {
        var list=this.children["/"+parent];if(list==undefined)return;list=list.slice();var self=this;list.sort(function(a,b){return self.compare(a,b);});
        for(var i=0;i<list.length;i++){this.rows.push(list[i]);if(list[i].directory&&this.expanded[list[i].path])this.addTree(list[i].path);}
    }
    function filter()
    {
        this.rows=[];var q=this.query.toLowerCase();
        if(q!=""){
            for(var i=0;i<this.entries.length;i++){var entry=this.entries[i];if(!entry.directory&&(entry.name+" "+entry.relative).toLowerCase().indexOf(q)>=0)this.rows.push(entry);}
            var self=this;this.rows.sort(function(a,b){return self.compare(a,b);});
        }else this.addTree("");
        this.offset=Math.max(0,Math.min(this.offset,Math.max(0,this.rows.length-21)));this.cursor=Math.max(0,Math.min(this.cursor,this.rows.length-1));this.render();
    }
    function render()
    {
        this.ui.searchHint._visible=this.query==""&&!this.editing();
        this.text(this.ui.count,this.indexing?"Finding presets...":this.rows.length==0?"No matching presets":(this.offset+1)+" - "+Math.min(this.offset+21,this.rows.length)+" / "+this.rows.length);
        this.ui.browser=this;this.ui.onScrollTo=function(offset){var b=this.browser;b.offset=offset;clearInterval(b.timer);b.pending=undefined;b.render();};
        openrm.ScrollBar.update(this.ui.scrollbar,this.offset,21,this.rows.length);
        // Date / size columns: right-aligned, as wide as their widest visible value.
        var c=this.columns;var dateWidth=0;var sizeWidth=0;
        for(var j=0;j<21;j++){
            var cell=this.ui["row"+j];var item=this.rows[this.offset+j];if(item==undefined)continue;
            this.column(cell.date,c.showDate&&!item.directory?this.dateLabel(item.modified):"");this.column(cell.size,c.showSize&&!item.directory?this.sizeLabel(item.size):"");
            cell.date._visible=c.showDate;cell.size._visible=c.showSize;
            dateWidth=Math.max(dateWidth,cell.date.textWidth);sizeWidth=Math.max(sizeWidth,cell.size.textWidth);
        }
        // Authored: the name's start and the right edge of the size column.
        var edge=openrm.Layout.home(this.ui.row0.size);var name=openrm.Layout.home(this.ui.row0.label);
        var right=edge.x+edge.w;var sizeX=right-(c.showSize?sizeWidth+6:0);var dateX=sizeX-(c.showDate?dateWidth+(c.showSize?14:6):0);
        for(var i=0;i<21;i++){
            var clip=this.ui["row"+i];var entry=this.rows[this.offset+i];clip._visible=entry!=undefined;
            if(entry==undefined)continue;
            this.bind(clip,(entry.directory?(this.expanded[entry.path]?"-  ":"+  "):"")+entry.name,"choose",entry);
            var indent=this.query==""?Math.min(entry.depth,7)*12:0;clip.label._x=name.x+indent;
            clip.size._x=sizeX;clip.size._width=right-sizeX;clip.date._x=dateX;clip.date._width=Math.max(0,sizeX-dateX-(c.showSize?8:0));
            clip.label._width=Math.max(40,(c.showDate||c.showSize?dateX-8:right-6)-name.x-indent);
            // Keyboard / gamepad: the highlight follows the cursor, folders included, so a
            // folder can be reached and opened or closed (A / Enter). Mouse: the chosen preset.
            clip.chosen=this.keyboard?this.offset+i==this.cursor:this.selected!=undefined&&entry.path==this.selected.path;
            clip.gotoAndStop(clip.chosen?"Selected":"Default");
            clip.onRollOver=function(){if(!this.owner.interactive())return;if(this.owner.keyboard){this.owner.keyboard=false;this.owner.render();}this.gotoAndStop("Selected");if(!this.data.directory)this.owner.schedule(this.data);};
            clip.onRollOut=function(){this.gotoAndStop(this.chosen?"Selected":"Default");this.owner.cancelScheduled(this.data);};
        }
    }
    // sDateFormat: YYYY, YY, MM, DD (date), hh, mm, ss (time), other characters as written;
    // "relative" = Today / Yesterday / 3 days ago.
    function dateLabel(time)
    {
        if(!(time>0))return "";var f=this.columns.dateFormat;
        if(f.toLowerCase()=="relative"){
            var days=Math.floor((new Date().getTime()-time)/86400000);
            return days<=0?"Today":days==1?"Yesterday":days<31?days+" days ago":days<365?this.ago(Math.floor(days/30.4),"month"):this.ago(Math.floor(days/365),"year");
        }
        var d=new Date(time);var out="";var i=0;
        while(i<f.length){
            var t4=f.substr(i,4).toUpperCase();var t2=f.substr(i,2);var u2=t2.toUpperCase();
            if(t4=="YYYY"){out+=d.getFullYear();i+=4;}
            else if(u2=="YY"){out+=this.two(d.getFullYear()%100);i+=2;}
            else if(t2=="MM"){out+=this.two(d.getMonth()+1);i+=2;}
            else if(u2=="DD"){out+=this.two(d.getDate());i+=2;}
            else if(u2=="HH"){out+=this.two(d.getHours());i+=2;}
            else if(t2=="mm"){out+=this.two(d.getMinutes());i+=2;}
            else if(u2=="SS"){out+=this.two(d.getSeconds());i+=2;}
            else{out+=f.charAt(i);i++;}
        }
        return out;
    }
    function ago(n,unit){return n+" "+unit+(n==1?"":"s")+" ago";}
    function two(n){return (n<10?"0":"")+n;}
    function sizeLabel(bytes){if(!(bytes>=0))return "";if(bytes<1024)return bytes+" B";if(bytes<1048576)return Math.ceil(bytes/1024)+" KB";return Math.round(bytes/104857.6)/10+" MB";}
    function choose(entry)
    {
        if(entry==undefined)return;
        for(var i=0;i<this.rows.length;i++)if(this.rows[i].path==entry.path)this.cursor=i;
        if(entry.directory){this.folder=entry.path;this.expanded[entry.path]=!this.expanded[entry.path];this.filter();return;}
        this.folder=entry.parent;
        // Click / A loads: confirm as soon as the preset's race and sex are known.
        this.selected=entry;this.applyRequested=entry;this.request(entry);this.render();this.applyWhenReady();
    }
    function applyWhenReady()
    {
        var entry=this.applyRequested;if(entry==undefined||this.selected==undefined||entry.path!=this.selected.path)return;
        if(this.choices[entry.path]==undefined&&String(entry.path).substr(-5).toLowerCase()!=".slot")return;
        this.applyRequested=undefined;this.owner.onPresetApply(entry,this.choices[entry.path]);
    }
    function schedule(entry){
        if(this.gesture!=undefined)return;
        // Invalidate unfinished preparation immediately, not 140 ms later
        // when the new row's debounce expires. Keep warm scene cache entries.
        if(this.target!=undefined&&this.target.path!=entry.path&&this.displayed==undefined){
            ++this.generation;this.target=undefined;this.contexts=[];this.contextIndex=-1;
            this.ui.context._visible=false;this.owner.onPresetCancel();
        }
        clearInterval(this.timer);this.pending=entry;this.timer=setInterval(this,"hover",140);
    }
    function cancelScheduled(entry){if(this.pending==entry){clearInterval(this.timer);this.timer=undefined;this.pending=undefined;}}
    function hover(){clearInterval(this.timer);this.timer=undefined;var entry=this.pending;this.pending=undefined;if(this.interactive()&&entry!=undefined)this.request(entry);}
    function clearImage(){this.stopZoom();this.endView();for(var i=0;i<2;i++){this.ui["image"+i]._visible=false;if(this.loaders[i]!=undefined)this.loaders[i].unloadClip(this.ui["image"+i].content);}this.displayed=undefined;this.viewControls();}
    function request(entry)
    {
        clearInterval(this.timer);this.timer=undefined;this.pending=undefined;
        if(this.target!=undefined&&this.target.path==entry.path)return;
        this.target=entry;this.contexts=[];this.contextIndex=-1;this.ui.context._visible=false;
        ++this.generation;this.clearImage();this.text(this.ui.name,entry.name);this.text(this.ui.path,entry.relative);
        this.busy();this.owner.onPresetPreview(entry,this.generation);
    }
    function setContexts(token,contexts,problem,inferred,warning)
    {
        if(!this.ready||token!=this.generation)return;
        this.contexts=contexts==undefined?[]:contexts;this.contextIndex=this.contexts.length>0?0:-1;
        this.text(this.ui.path,warning!=undefined&&warning!=""?warning:this.target.relative);
        var previous=this.choices[this.target.path];
        for(var i=0;i<this.contexts.length;i++)if(previous!=undefined&&previous.race==this.contexts[i].race&&previous.sex==this.contexts[i].sex)this.contextIndex=i;
        this.contextProblem=problem!=undefined&&problem!="";
        this.ui.context._visible=this.contexts.length>0&&!this.contextProblem;this.text(this.ui.context.label,this.contextIndex<0?"Choose race / sex  >":this.contexts[this.contextIndex].label);this.alignContext();
        if(this.contextProblem){this.applyRequested=undefined;this.message(problem);return;}
        if(this.contextIndex<0){this.applyRequested=undefined;this.message(this.contexts.length?"Choose the race and sex for this preview":"No compatible race / sex found");return;}
        this.renderContext();this.applyWhenReady();
    }
    function cycleContext()
    {
        if(!this.contexts.length||this.contextProblem)return;
        this.contextIndex=(this.contextIndex+1)%this.contexts.length;
        this.text(this.ui.context.label,this.contexts[this.contextIndex].label+"  >");this.alignContext();++this.generation;this.clearImage();this.renderContext();
    }
    function renderContext(){this.camera=this.defaultCamera();this.choices[this.target.path]=this.contexts[this.contextIndex];this.busy();this.owner.onPresetContext(this.target,this.contexts[this.contextIndex],this.generation);}
    function image(token,url,warning)
    {
        if(!this.ready||token!=this.generation||typeof url!="string"||url=="")return;
        if(warning!=undefined&&warning!="")this.text(this.ui.path,warning);
        // Double buffering prevents an old asynchronous image from being
        // relabelled as a new preset. Only the matching request can be shown.
        var slot=token%2;var clip=this.ui["image"+slot];clip._visible=false;
        if(this.loaders[slot]!=undefined)this.loaders[slot].unloadClip(clip.content);
        var loader=new MovieClipLoader();var listener={owner:this,token:token,slot:slot};
        listener.onLoadInit=function(content){this.owner.imageLoaded(this.token,this.slot,content);};
        listener.onLoadError=function(){this.owner.failed(this.token,"Preview image unavailable");};
        loader.addListener(listener);this.loaders[slot]=loader;loader.loadClip(url,clip.content);
    }
    function imageLoaded(token,slot,content)
    {
        if(!this.ready||token!=this.generation)return;
        var w=content._width;var h=content._height;if(w<=0||h<=0){this.failed(token,"Preview image unavailable");return;}
        // Skyrim's img:// clip can expose square logical bounds even for our
        // verified 1024x576 DDS. Fit the render aspect, not those clip bounds.
        // Absolute dimensions also avoid inherited scaling when reusing a slot.
        // Fit into the authored viewport; the image slots share its origin.
        var vw=this.ui.viewport._width;var vh=this.ui.viewport._height;
        var scale=Math.min(vw/1024,vh/984);var width=1024*scale;var height=984*scale; // native previewWidth x previewHeight
        content._width=width;content._height=height;content._x=(vw-width)/2;content._y=(vh-height)/2;
        this.ui["image"+(1-slot)]._visible=false;this.ui["image"+slot]._visible=true;this.displayed=this.target.path;this.message("");this.viewControls();
    }
    function defaultCamera(){return {yaw:0,pitch:0,panX:0,panY:0,zoom:1};}
    function viewControls(){var enabled=this.displayed!=undefined;this.ui.viewport.enabled=enabled;this.ui.resetView._alpha=enabled?100:40;}
    function overPreview(){return openrm.Layout.over(this.ui,this.ui.viewport,0);}
    function sendView(){var c=this.camera;this.owner.onPresetView(this.generation,1,c.yaw,c.pitch,c.panX,c.panY,c.zoom);}
    function resetView(){if(!this.interactive()||this.displayed==undefined)return;this.stopZoom();this.endView();this.camera=this.defaultCamera();this.sendView();}
    function beginView()
    {
        if(!this.interactive()||this.displayed==undefined||!this.overPreview())return;
        this.stopZoom();
        Selection.setFocus(null);this.owner.onPresetTextInput(false);this.gesture=Key.isDown(32)?"rotate":Key.isDown(16)?"pan":"rotate";
        this.pointer={x:this.ui.viewport._xmouse,y:this.ui.viewport._ymouse};
    }
    function moveView()
    {
        if(this.gesture==undefined)return;if(!this.interactive()||this.displayed==undefined){this.endView();return;}
        var p={x:this.ui.viewport._xmouse,y:this.ui.viewport._ymouse};var dx=p.x-this.pointer.x;var dy=p.y-this.pointer.y;this.pointer=p;
        var c=this.camera;if(dx==0&&dy==0)return;
        if(this.gesture=="pan"){c.panX=Math.max(-4,Math.min(4,c.panX+dx/414));c.panY=Math.max(-4,Math.min(4,c.panY+dy/414));}
        else{c.yaw=(c.yaw+dx*.01)%(Math.PI*2);c.pitch=(c.pitch+dy*.01)%(Math.PI*2);}
        this.sendView();
    }
    function endView(flush){if(flush)this.moveView();this.gesture=undefined;this.pointer=undefined;}
    function stopZoom(){clearInterval(this.zoomTimer);this.zoomTimer=undefined;this.zoomMotion=undefined;}
    function stepZoom()
    {
        var m=this.zoomMotion;if(m==undefined)return;
        if(!this.interactive()||this.displayed==undefined||m.token!=this.generation){this.stopZoom();return;}
        var t=Math.max(0,Math.min(1,(getTimer()-m.started)/220));var ease=1-Math.pow(1-t,3);var c=this.camera;
        // Return pan to the renderer's automatic head/body framing while
        // zooming. Log interpolation keeps equal wheel steps proportional.
        c.zoom=t==1?m.target:m.zoom*Math.pow(m.target/m.zoom,ease);
        c.panX=m.x*(1-ease);c.panY=m.y*(1-ease);this.sendView();
        if(t==1)this.stopZoom();
    }
    function zoomView(delta)
    {
        if(!this.interactive()||this.displayed==undefined||!isFinite(delta)||delta==0)return;
        this.endView(true);
        // Accumulate fast wheel events against the destination, not a partly
        // animated frame; replace the motion from its current visible state.
        var target=this.zoomMotion==undefined?this.camera.zoom:this.zoomMotion.target;
        this.stepZoom();this.stopZoom();var c=this.camera;
        target=Math.max(.15,Math.min(12,target*Math.pow(1.15,delta)));
        if(target==c.zoom&&c.panX==0&&c.panY==0)return;
        this.zoomMotion={token:this.generation,started:getTimer(),zoom:c.zoom,x:c.panX,y:c.panY,target:target};
        this.zoomTimer=setInterval(this,"stepZoom",16);
    }
    // Controller right stick (from the native input hook): left / right turn, up / down zoom.
    // Applied per frame while deflected; the game only reports changes.
    function stick(x,y)
    {
        if(!this.interactive()||this.displayed==undefined){this.stopStick();return false;}
        this.stickX=Math.abs(x)>.2?x:0;this.stickY=Math.abs(y)>.2?y:0;
        if(this.stickX==0&&this.stickY==0)this.stopStick();
        else if(this.stickTimer==undefined){this.endView();this.stopZoom();this.stickTimer=setInterval(this,"stepStick",16);}
        return true;
    }
    function stepStick()
    {
        if(!this.interactive()||this.displayed==undefined){this.stopStick();return;}
        var c=this.camera;c.yaw=(c.yaw+this.stickX*.035)%(Math.PI*2);c.zoom=Math.max(.15,Math.min(12,c.zoom*Math.pow(1.025,this.stickY)));
        this.sendView();
    }
    function stopStick(){clearInterval(this.stickTimer);this.stickTimer=undefined;this.stickX=this.stickY=0;}
    function wheel(delta){if(this.overPreview())this.zoomView(delta);else this.scroll(delta);}
    function failed(token,message){if(this.ready&&token==this.generation){this.clearImage();this.message(message);}}
    function message(value){this.ui.spinner._visible=false;this.text(this.ui.message,value);this.ui.message._visible=value!="";}
    // Building the preview: the loading spinner instead of a text.
    function busy(){this.message("");this.ui.spinner._visible=true;}
    function apply()
    {
        if(this.selected==undefined)return;
        // Hover can show B while A remains selected. Apply always names and
        // confirms A, never whichever image happened to finish last.
        var context=this.choices[this.selected.path];
        if(context==undefined&&String(this.selected.path).substr(-5).toLowerCase()!=".slot"){this.message("Wait for the preset's race and sex to load");this.request(this.selected);return;}
        this.owner.onPresetApply(this.selected,context);
    }
    function refresh(){this.owner.onPresetRefresh();}
    function save(){this.owner.onPresetSave();}
    function back(){this.owner.onPresetBack();}
    function editing(){return Selection.getFocus()==String(this.ui.search);}
    function scroll(delta){this.offset=Math.max(0,Math.min(this.offset-delta*3,Math.max(0,this.rows.length-21)));clearInterval(this.timer);this.pending=undefined;this.render();}
    function navigate(delta)
    {
        this.keyboard=true;
        this.cursor=Math.max(0,Math.min(this.rows.length-1,this.cursor+delta));
        if(this.cursor<this.offset)this.offset=this.cursor;if(this.cursor>=this.offset+21)this.offset=this.cursor-20;
        var entry=this.rows[this.cursor];if(entry!=undefined&&!entry.directory){this.selected=entry;this.applyRequested=undefined;this.request(entry);}this.render();
    }
    function dispose(){this.stopStick();if(this.settingsListener!=undefined){Mouse.removeListener(this.settingsListener);this.settingsListener=undefined;}this.ready=false;++this.generation;clearInterval(this.timer);this.clearImage();Mouse.removeListener(this.mouseListener);this.mouseListener=undefined;delete this.ui.search.onChanged;delete this.ui.search.onSetFocus;delete this.ui.search.onKillFocus;}
}
