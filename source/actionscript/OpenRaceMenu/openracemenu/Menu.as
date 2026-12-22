class openracemenu.Menu
{
    var root; var ui; var bridge; var model; var navigation; var sculpt; var presets; var camera; var colors; var dyes;
    var ready; var initialized; var mode; var platform; var ps3; var modal; var nameEnabled; var nameConfigured; var textEntry;
    var mouseListener; var inputDelegate; var heldKeys; var pending; var timer; var clipboard;
    var lightPressed; var activeSlider; var dragSlider; var dragTimer; var detailOffset;
    var bottomLoader; var focusPanel; var disposed; var finishKey;var detailBrowser;var presetBrowser;
    var leftList;var searchShortcut;var announcedSliders;var announcedCategories;var readinessTimer;var hairPending;var pendingRace;var lastDiagnostic;
    var confirmationToken;var confirmationTimer;var presetApplyKey;var adjustRepeat;var introDone;var introTimer;var apprentice;
    // Authored places (openrm.Layout): panels per mode, button row and bar, dialog kinds.
    var places;var wide;var hints;var barHome;var bottomShift;var dialogPlaces;var modalAlpha;
    function Menu(movie)
    {
        this.root=movie;this.ui=this.root.RaceSexMenuBaseInstance.RaceSexPanelsInstance;
        this.bridge=new openracemenu.Bridge(this.root);this.model=new openracemenu.Model();
        this.navigation=new openracemenu.Navigation(this);this.leftList=new openracemenu.LeftList(this);
        this.sculpt=new openracemenu.Sculpt(this);this.presets=new openracemenu.Presets(this);
        this.camera=new openracemenu.Camera(this);this.colors=new openracemenu.Colors(this);this.dyes=new openracemenu.Dyes(this);
        this.textEntry=new openracemenu.TextEntry(this);this.apprentice=new openracemenu.compat.Apprentice(this);
        this.detailBrowser=new openracemenu.Details(this);
        this.presetBrowser=new openracemenu.PresetHost(this);
        this.mode=0;this.platform=0;this.nameEnabled=false;this.detailOffset=0;this.focusPanel=0;
        this.initialized=false;this.announcedSliders=0;this.announcedCategories=0;this.hairPending=false;this.pendingRace=false;
        this.heldKeys={};this.wide={left:0,right:0};
        this.confirmationToken=0;
        var callbacks=["SetCategoriesList","SetRaceList","SetOptionSliders","SetNameText","SetRaceText","ShowTextEntry","ShowTextEntryField","HideLoadingIcon","FadeOut","moveCategoriesUp"];
        for(var i=0;i<callbacks.length;i++)this.bridge.callback(callbacks[i],this,callbacks[i]);
        var papyrus=["RSM_AddSliders","RSM_AddCategories","RSM_SetSliderParameters","RSM_SetSliderParametersEx","RSM_AddWarpaints","RSM_AddBodyPaints","RSM_AddHandPaints","RSM_AddFeetPaints","RSM_AddFacePaints","RSM_AddTints","RSM_AddBodyTints","RSM_AddHandTints","RSM_AddFeetTints","RSM_AddFaceTints","RSM_ToggleLoader","RSM_ExtendRace","RSM_LoadClipboard","RSM_SaveClipboard","RSM_SetPresetSlot"];
        for(var j=0;j<papyrus.length;j++)this.ui[papyrus[j]]=openracemenu.Bridge.bind(this,papyrus[j]);
        this.ui.AddAction=openracemenu.Bridge.bind(this.sculpt,"addAction");
        // Apprentice's plugin calls this on every open (its path for menus without RaceMenu's racePanel).
        this.ui.InitData=openracemenu.Bridge.bind(this.apprentice,"init");
        // Hidden until set up and filled; the authored layout must never flash on open.
        this.ui._alpha=0;
        this.root.onEnterFrame=openracemenu.Bridge.bind(this,"mount");
    }
    function mount()
    {
        if(this.ui.settings.row0.label==undefined) return;
        delete this.root.onEnterFrame;this.ready=true;this.ui.dialog._visible=false;this.ui.colorPickerHost._visible=false;this.ui.meshEditorHost._visible=false;
        openracemenu.Widgets.translator=this.ui.status;
        // Before anything is moved: where the SWF puts it.
        this.places=openrm.Layout.poses(this.ui,["Sliders","Camera","Sculpt"],["settings","status","statusBack"]);
        this.dialogPlaces=openrm.Layout.poses(this.ui.dialog,["List","Confirm","Input"],["background"]);
        this.dock();
        this.hints=openrm.Layout.area(this.ui.hints);this.barHome=this.ui.bottom==undefined?672:this.ui.bottom._y;
        openracemenu.Widgets.disabledAlpha=openrm.Layout.look(this.ui.disabledLook);this.modalAlpha=openrm.Layout.look(this.ui.modalLook);
        // Lists scroll with SkyUI scrollbars; the 1 - 16 / N counters are gone.
        this.ui.settings.position._visible=false;this.ui.navigation.position._visible=false;
        _global.ormUppercaseTitles=this.textSetting("uppercaseTitles");
        openracemenu.Widgets.diamondSwatches=this.textSetting("diamondSwatches");
        // Set like every other title: Skyrim places processed text lower than authored text.
        openracemenu.Widgets.title(this.ui.navigation.title,"Categories");
        this.ui.settings.owner=this;this.ui.settings.onScrollTo=function(offset){this.owner.scrollSettings(offset);};
        this.ui.navigation.owner=this;this.ui.navigation.onScrollTo=function(offset){this.owner.navigation.offset=offset;this.owner.navigation.render();};
        this.ui.statusBack._visible=false;this.raiseBottom();this.setupSettingsMenu();

        this.ui.dialog.owner=this;this.ui.dialog.onScrollTo=function(offset){var o=this.owner;if(o.modal.kind!="list")return;o.modal.offset=offset;o.renderDialog();};
        this.textEntry.mount();
        this.ui.detailHost._visible=false;
        this.ui.settings.search.text="";this.ui.settings.search.owner=this;
        this.ui.settings.search.onChanged=function(){if(this.owner.leftList.active())this.owner.leftList.search(this.text);else{this.owner.model.query=this.text;this.owner.model.offset=0;this.owner.model.selected=0;this.owner.refresh();}};
        this.ui.settings.search.onSetFocus=function(){this.owner.bridge.textInput(true);this.owner.ui.settings.searchHint._visible=false;};
        this.ui.settings.search.onKillFocus=function(){this.owner.bridge.textInput(false);this.owner.searchAppearance();};
        this.mouseListener={owner:this};
        this.mouseListener.onMouseWheel=function(delta){this.owner.wheel(delta);};
        this.mouseListener.onMouseMove=function(){this.owner.mouseMove();};
        this.mouseListener.onMouseUp=function(){this.owner.mouseUp();};
        Mouse.addListener(this.mouseListener);
        this.inputDelegate=gfx.managers.InputDelegate.instance;
        this.inputDelegate.addEventListener("input",this,"onInput");
        // In Skyrim the bar is the imported timeline instance; prepare it before the first hints.
        this.prepareBottom(this.ui.bottom);
        this.setPlatform(this.platform,this.ps3);this.setMode(0);
        if(this.ui.bottom==undefined) {
            this.bottomLoader=new MovieClipLoader();var listener={owner:this};
            listener.onLoadInit=function(clip){
                var bar=clip.attachMovie("BottomBar","bar",1);this.owner.ui.bottom=bar;
                this.owner.prepareBottom(bar);
                this.owner.fitBottom();clip.owner=this.owner;clip.onEnterFrame=function(){if(this.bar.buttonPanel.buttons.length>0){this.owner.setPlatform(this.owner.platform,this.owner.ps3);delete this.onEnterFrame;}};
            };
            this.bottomLoader.addListener(listener);this.bottomLoader.loadClip("openrm/skyui/bottombar.swf",this.ui.library);
        }
        this.initExtensions();
        // Open animation once the game has sent the sliders (at the latest after 0.4 s).
        if(this.model.sliders.length>0)this.introTimer=setInterval(this,"intro",50);else this.introTimer=setInterval(this,"intro",400);
    }
    // Wide screens: panels keep their authored distance to the real screen edges, as in SkyUI.
    // Dialogs stay centred. Nothing moves on 16:9.
    function dock()
    {
        this.wide=openrm.Layout.overhang(this.ui);
        openrm.Layout.shift(this.ui,["navigation","settings","hints","detailHost"],-this.wide.left);
        openrm.Layout.shift(this.ui,["modeTabs","details","colorPickerHost","identity","status","statusBack"],this.wide.right);
        for(var mode in this.places){var place=this.places[mode];place.settings.x-=this.wide.left;place.status.x+=this.wide.right;place.statusBack.x+=this.wide.right;}
    }
    // SkyUI-style opening: the menu fades in, the side panels slide in from the left.
    function intro()
    {
        clearInterval(this.introTimer);this.introTimer=undefined;if(this.introDone||this.disposed)return;this.introDone=true;
        openracemenu.Motion.play(this.ui,250,0,100);
        openracemenu.Motion.play(this.ui.navigation,320,100,100,-24,0,0,0);
        this.panelIn(this.ui.settings,320,24);
    }
    // A panel slides in from the left and fades in (tab change: shorter and closer).
    function panelIn(clip,ms,distance)
    {
        if(clip==undefined||!clip._visible)return;
        clip.ormHomeX=clip._x;clip.ormHomeY=clip._y;
        openracemenu.Motion.play(clip,ms,0,100,-distance,0,0,0);
    }
    function initExtensions()
    {
        this.bridge.reconnect();
        if(!this.ready)return;
        this.publishReadiness();
        if(!this.bridge.available("GetSliderData")) this.status("SKSE CharGen unavailable - vanilla controls remain available");
    }
    function publishReadiness()
    {
        if(!this.ready||typeof this.bridge.api.SendModEvent!="function")return;
        if(this.announcedCategories!=this.model.categoryGeneration){
            this.announcedCategories=this.model.categoryGeneration;
            this.bridge.event("RSM_CategoriesInitialized","",0);
        }
        // One Initialized / Reinitialized event, 500 ms after the
        // first SetOptionSliders of a burst, not one per slider generation.
        if(this.announcedSliders!=this.model.generation&&this.readinessTimer==undefined)
            this.readinessTimer=setInterval(this,"announceSliders",500);
    }
    function announceSliders()
    {
        clearInterval(this.readinessTimer);this.readinessTimer=undefined;
        if(this.disposed||this.announcedSliders==this.model.generation)return;
        // A preset load or race / sex change is still rebuilding: wait for it.
        if(this.presets.sync!=undefined||this.presets.application.pending!=undefined){this.readinessTimer=setInterval(this,"announceSliders",500);return;}
        var event=this.initialized?"RSM_Reinitialized":"RSM_Initialized";
        // Advance before dispatch: Papyrus/host callbacks can be reentrant.
        this.announcedSliders=this.model.generation;if(!this.initialized)this.hairPending=true;this.initialized=true;
        this.bridge.event(event,"",0);
    }
    // RaceMenu's script sends the hair colour as 0 on open and only reads the real one after a
    // hair colour change: ask for it, so the Hair Color swatch shows it. Skyrim resets a custom
    // colour on open and the script restores it before it sends its own warpaints. Asking
    // earlier makes the script keep the reset colour.
    function requestHair(warpaints)
    {
        if(!this.hairPending||String(warpaints[0]).indexOf("$Male Warpaint 01;;")!=0)return;
        this.hairPending=false;this.bridge.event("RSM_SliderChange","ChangeHairColorPreset",0);
    }
    function diagnostic(message)
    {
        this.lastDiagnostic=message;this.status(message);
        if(typeof this.bridge.api.Log=="function")this.bridge.api.Log("OpenRaceMenu: "+message);
    }
    function setPlatform(value,switchPS3)
    {
        var switched=this.bridge.gamepad!=(value!=0);
        this.platform=value;this.ps3=switchPS3;this.bridge.gamepad=value!=0;this.bridge.mappedKeys=undefined;
        if(!this.ready)return;
        // The controller switches secondary on, the keyboard holds it: neither may leave it on for the other.
        if(switched)this.camera.secondaryKey(false);
        this.ui.bottom.setPlatform(this.platform,this.ps3);this.textEntry.setPlatform();this.bottomHints();
    }
    // The bottom bar stays above the full-height part / preset browsers. In Skyrim it is the
    // imported "bottom" instance (depth 28); without the import (e.g. Ruffle) it is loaded into
    // "library" (33). Find the panel-level clip that holds it and move the browser host to the
    // nearest free depth below it.
    function raiseBottom()
    {
        var host=this.ui.detailHost;var parent=host._parent;var holder=this.ui.bottom;
        while(holder!=undefined&&holder._parent!=parent)holder=holder._parent;
        if(holder==undefined||host.getDepth()<holder.getDepth())return;
        // Timeline depths are negative in ActionScript (authored depth - 16384).
        var top=holder.getDepth();for(var d=top-1;d>top-64;d--)if(parent.getInstanceAtDepth(d)==undefined){host.swapDepths(d);return;}
    }
    // openrm.ini [BottomBar] iWrapWidth / iRowSpacing: SkyUI's ButtonPanel lays the
    // buttons out in one row; afterwards they are moved into rows no wider than the
    // limit, the last row on the bar's own line and earlier rows above it.
    // SkyUI 6's own bottombar.swf (shipped unchanged): its inventory stats card has no
    // consumer here. Hide it and hook the row wrapping into its ButtonPanel.
    function prepareBottom(bar)
    {
        if(bar==undefined)return;
        bar.playerInfoCard._visible=false;bar.playerInfoCard._alpha=0;
        this.wrapBottom(bar.buttonPanel);this.fitBottom();
    }
    // SkyUI's bar art is 1280 wide from x 0. Stretch the bar across the visible stage
    // (wider on 21:9 / 32:9) and counter-scale the buttons so they stay undistorted.
    function fitBottom()
    {
        var bar=this.ui.bottom;if(bar==undefined)return;
        bar._x=-this.wide.left;bar._xscale=(1280+this.wide.left+this.wide.right)/1280*100;
        // Grow upwards for wrapped / larger rows; the art's bottom edge stays put (75 px high).
        var rise=this.bottomRise!=undefined?this.bottomRise:0;var top=this.barHome-rise;
        bar._y=top;bar._yscale=(75+rise)/75*100;
        var scale=this.bottomScale();this.fitIdentity(scale);
        var panel=bar.buttonPanel;if(panel==undefined)return;
        panel._xscale=scale*100*100/bar._xscale;panel._yscale=scale*100*100/bar._yscale;
        var rowTop=this.bottomRowTop!=undefined?this.bottomRowTop:this.hints.y;
        panel._y=(rowTop-top)*100/bar._yscale;
    }
    // The player name / race on the right of the bar: font size and place are authored, only
    // fButtonScale resizes it. Its right edge stays put and it stays centred on the buttons.
    function fitIdentity(scale)
    {
        var field=this.ui.identity;if(field==undefined)return;
        var base=openrm.Layout.home(field);
        field._xscale=field._yscale=scale*100;
        field._x=base.x+base.w*(1-scale);field._y=base.y+(this.bottomShift||0)+base.h*(1-scale)/2;
    }
    // openrm.ini [BottomBar] fButtonScale (0.5 - 2).
    function bottomScale()
    {
        var settings=this.bridge.api.plugins.OpenRaceMenuPreviews.Settings;
        var scale=settings!=undefined?Number(settings.bottomBarButtonScale):1;
        return isNaN(scale)||scale<=0?1:scale;
    }
    // Button row start: the authored hints area, in the bar's units.
    function bottomLeft(){var bar=this.ui.bottom;return (this.hints.x-bar._x)*100/bar._xscale;}
    function barTop(){return this.barHome-(this.bottomRise!=undefined?this.bottomRise:0);}
    function wrapBottom(panel)
    {
        if(panel==undefined||panel.skyuiLayout!=undefined)return;
        panel.ormOwner=this;panel.skyuiLayout=panel.doUpdateButtons;
        panel.doUpdateButtons=function(){this.skyuiLayout();this.ormOwner.layoutBottomRows(this);};
    }
    // Widths and spacing from the ini are screen pixels; the panel is scaled by fButtonScale,
    // so they are divided by it here. The bar and the status box rise with the rows.
    function layoutBottomRows(panel)
    {
        var settings=this.bridge.api.plugins.OpenRaceMenuPreviews.Settings;var scale=this.bottomScale();
        var limit=settings!=undefined?Number(settings.bottomBarWrapWidth)/scale:0;var gap=settings!=undefined?Number(settings.bottomBarRowSpacing):4;
        var rows=[[]];var x=0;var height=0;
        for(var i=0;i<panel.buttons.length;i++){
            var b=panel.buttons[i];if(!(b.label.length>0&&b._visible))continue;
            b._y=0;height=Math.max(height,b._height);
            if(limit>0&&x>0&&x+b.width>limit){rows.push([]);x=0;}
            rows[rows.length-1].push(b);x+=b.width+panel.spacing;
        }
        if(rows.length>1){
            for(var r=0;r<rows.length;r++){
                var y=-(rows.length-1-r)*(height+gap/scale);var at=0;
                for(var k=0;k<rows[r].length;k++){rows[r][k]._x=at;rows[r][k]._y=y;at+=rows[r][k].width+panel.spacing;}
            }
        }
        // The last row ends where the authored hints area ends, and the bar's top edge keeps
        // the area's distance: the bar grows upwards for more / larger rows and shrinks for
        // smaller ones.
        var rowHeight=height*scale;var stack=rows.length*rowHeight+(rows.length-1)*gap;var end=this.hints.y+this.hints.h;
        var top=Math.min(700,end-stack-(this.hints.y-this.barHome));
        this.bottomRowTop=end-rowHeight;
        this.bottomRise=this.barHome-top;this.bottomShift=(height-stack)/2;
        this.fitBottom();this.layoutStatus();
        if(this.raceSkills!=undefined)this.showRaceSkills(this.raceSkills);
    }
    function bottomHints()
    {
        var panel=this.ui.bottom.buttonPanel;if(panel==undefined)return;this.raiseBottom();
        panel.isReversed=false;
        // A MappedButton without a platform resolves named controls as gamepad keys; a bar
        // whose buttons were built after setPlatform (reskinned bottombar.swf) would show them.
        panel.setPlatform(this.platform,this.ps3);
        this.fitBottom();this.ui.bottom.positionElements(this.bottomLeft(),this.hints.x+this.hints.w);
        // ButtonPanel reuses its six instances; clear our old actions when a
        // slot changes role. Activate on click/release, like Vanilla Done.
        for(var i=0;i<panel.buttons.length;i++){
            var button=panel.buttons[i];var methods=["done","back","cycleFocus","returnToSliders","detailOriginal","detailMods","detailSearch","detailTags","presetApply","presetSearch","presetContext","presetSave","presetDetails","presetResetView","detailFilter","presetOptions"];
            for(var j=0;j<methods.length;j++){button.removeEventListener("press",this,methods[j]);button.removeEventListener("click",this,methods[j]);}
            button.disableFocus=true;button.disabled=true;
        }
        panel.clearButtons();
        if(this.mode==1&&this.modal!=undefined){
            var accept=this.addHint(panel,{text:openracemenu.Widgets.tr("Confirm"),controls:this.platform==0?{keyCode:28}:{name:"Accept",context:1}});accept.disabled=false;accept.addEventListener("click",this,"done");
            var cancel=this.addHint(panel,{text:openracemenu.Widgets.tr("Back"),controls:this.platform==0?{keyCode:15}:{name:"Cancel",context:1}});cancel.disabled=false;cancel.addEventListener("click",this,"back");
            panel.updateButtons(true);return;
        }
        if(this.mode==1&&this.modal==undefined){
            var presetActions=[{text:"Apply preset",key:18,method:"presetApply",pad:{keyCode:276}},{text:"Back",key:15,method:"back",pad:{name:"Cancel",context:1}},{text:"Search",key:57,method:"presetSearch"},{text:"Race / sex",key:46,method:"presetContext",pad:[{keyCode:openracemenu.Bridge.PAD_LB},{keyCode:openracemenu.Bridge.PAD_RB}]},{text:this.platform==0?"Details":"List options",key:23,method:this.platform==0?"presetDetails":"presetOptions",pad:{name:"Sneak",context:0}},{text:"Save new",quick:63,control:"Quicksave",method:"presetSave",pad:{name:"Wait",context:0}},{text:"Reset view",method:"presetResetView",pad:{keyCode:279}}];
            for(var p=0;p<presetActions.length;p++){var a=presetActions[p];
                // Gamepad: no virtual keyboard for search (as RaceMenu); keyboard resets the view with its button.
                if(this.platform!=0?a.pad==undefined:a.key==undefined&&a.control==undefined)continue;
                var pb=this.addHint(panel,{text:openracemenu.Widgets.tr(a.text),controls:this.platform!=0?a.pad:a.control!=undefined?this.quickControl(a.control,a.quick):{keyCode:a.key}});pb.disabled=false;pb.addEventListener("click",this,a.method);}
            panel.updateButtons(true);return;
        }
        if(this.modal.kind=="color"&&this.platform!=0){
            var colorActions=[{text:"Apply",controls:{name:"Accept",context:1},method:"done"},{text:"Back",controls:{name:"Cancel",context:1},method:"back"},
                {text:"Adjust",controls:[{name:"Left",context:1},{name:"Right",context:1}]},{text:"+/- 10",controls:[{keyCode:openracemenu.Bridge.PAD_LT},{keyCode:openracemenu.Bridge.PAD_RT}]},
                {text:"Min / max",controls:[{keyCode:openracemenu.Bridge.PAD_LB},{keyCode:openracemenu.Bridge.PAD_RB}]}];
            for(var ci=0;ci<colorActions.length;ci++){var ca=colorActions[ci];var cb=this.addHint(panel,{text:openracemenu.Widgets.tr(ca.text),controls:ca.controls});if(ca.method!=undefined){cb.disabled=false;cb.addEventListener("click",this,ca.method);}}
            panel.updateButtons(true);return;
        }
        if(this.modal.kind=="details"){
            var view=this.detailBrowser.view;var picking=view.picking();
            var actions=[{text:view.filterOpen()?"Toggle":"Select",key:28,method:"done"},{text:"Back",key:15,method:"back"},{text:view.choosingTags?"Clear tags":"Original",key:14,method:"detailOriginal"},{text:"Filter",key:33,method:"detailFilter"},{text:"Search",key:57,method:"detailSearch"}];
            var detailPad={done:{name:"Accept",context:1},back:{name:"Cancel",context:1},detailOriginal:{name:"Wait",context:0},detailFilter:{keyCode:279}};
            for(var k=0;k<actions.length;k++){var a=actions[k];if(this.platform!=0&&detailPad[a.method]==undefined)continue;var btn=this.addHint(panel,{text:openracemenu.Widgets.tr(a.text),controls:this.platform==0?{keyCode:a.key}:detailPad[a.method]});btn.disabled=false;btn.addEventListener("click",this,a.method);}
            this.addHint(panel,{text:openracemenu.Widgets.tr(this.platform==0?"Zoom":"Page"),controls:this.platform==0?[{keyCode:201},{keyCode:209}]:[{keyCode:openracemenu.Bridge.PAD_LB},{keyCode:openracemenu.Bridge.PAD_RB}]});
            panel.updateButtons(true);return;
        }
        // RaceMenu's bottom bar: controls resolved from the game control map.
        var b=this.addHint(panel,{text:openracemenu.Widgets.tr("Done"),controls:{name:"Ready Weapon",context:0}});
        b.disabled=false;b.addEventListener("click",this,"done");
        if(this.mode==0){
            if(this.platform==0)this.addHint(panel,{text:openracemenu.Widgets.tr("Search"),controls:{name:"Jump",context:0}});
            this.addHint(panel,{text:openracemenu.Widgets.tr("Zoom"),controls:this.bridge.hintControl("Sprint")});
            if(this.platform!=0)this.addHint(panel,{text:openracemenu.Widgets.tr("Category"),controls:[{keyCode:openracemenu.Bridge.PAD_LB},{keyCode:openracemenu.Bridge.PAD_RB}]});
            this.addHint(panel,{text:openracemenu.Widgets.tr("Light"),controls:{name:this.platform==0?"Sneak":"Wait",context:0}});
            this.addHint(panel,{text:openracemenu.Widgets.tr("Adjust"),controls:[{name:"Left",context:1},{name:"Right",context:1}]});
        }else{
            var sliders=this.addHint(panel,{text:openracemenu.Widgets.tr("Sliders"),controls:this.platform==0?{keyCode:59}:{name:"Cancel",context:1}});sliders.disabled=false;sliders.addEventListener("click",this,"returnToSliders");
            if(this.mode==2){
                this.addHint(panel,{text:openracemenu.Widgets.tr(this.camera.secondary?"Primary":"Secondary"),controls:this.bridge.hintControl("Sprint")});
                this.addHint(panel,{text:openracemenu.Widgets.tr("Rate +"),controls:{name:"Activate",context:0}});
                this.addHint(panel,{text:openracemenu.Widgets.tr("Rate -"),controls:this.platform==0?{keyCode:15}:{name:"Wait",context:0}});
                if(this.platform!=0)this.addHint(panel,{text:openracemenu.Widgets.tr("Reset camera"),controls:{name:"Jump",context:0}});
            }else if(this.mode==3){
                if(this.platform==0)this.addHint(panel,{text:openracemenu.Widgets.tr(this.sculpt.secondaryHeld?"Primary":"Secondary"),controls:this.bridge.hintControl("Sprint")});
                if(this.platform==0||this.bridge.mappedKey("Quicksave")>=0)this.addHint(panel,{text:openracemenu.Widgets.tr("Export head"),controls:this.quickControl("Quicksave",63)});
                if(this.platform==0||this.bridge.mappedKey("Quickload")>=0)this.addHint(panel,{text:openracemenu.Widgets.tr("Import head"),controls:this.quickControl("Quickload",67)});
                if(!this.bridge.displaced("Shout"))this.addHint(panel,{text:openracemenu.Widgets.tr("Clear sculpt"),controls:{name:"Shout",context:0}});
                var focus=this.addHint(panel,{text:openracemenu.Widgets.tr("Panels"),controls:this.platform==0?{keyCode:64}:[{keyCode:openracemenu.Bridge.PAD_LB},{keyCode:openracemenu.Bridge.PAD_RB}]});focus.disabled=false;focus.addEventListener("click",this,"cycleFocus");
            }
        }
        panel.updateButtons(true);
    }
    // Controller hints name our fixed buttons (key codes), never game controls: SkyUI's
    // button panel would look those up in the game's control map.
    function addHint(panel,data){if(this.platform!=0)data.controls=this.padControls(data.controls);return panel.addButton(data);}
    function padControls(c)
    {
        if(c==undefined)return c;
        if(c instanceof Array){var list=[];for(var i=0;i<c.length;i++)list.push(this.padControls(c[i]));return list;}
        if(c.name==undefined)return c;
        var key=this.bridge.mappedKey(c.name);return key<0?undefined:{keyCode:key};
    }
    // RaceMenu plays Skyrim's menu sounds through GameDelegate PlaySound.
    function sound(name){this.bridge.game("PlaySound",[name]);}
    function returnToSliders(){if(this.modal==undefined)this.setMode(0);}
    function presetDetails(){if(this.mode==1&&this.modal==undefined)this.presetBrowser.showDetails();}
    function presetApply(){if(this.presetBrowser.onPresetInteractive())this.presetBrowser.view.apply();}
    function presetSearch(){if(this.presetBrowser.onPresetInteractive())this.presetBrowser.search();}
    function presetContext(){if(this.presetBrowser.onPresetInteractive())this.presetBrowser.view.cycleContext();}
    function presetOptions(){var view=this.presetBrowser.view;if(this.presetBrowser.onPresetInteractive()&&view!=undefined)view.toggleSettings();}
    function presetResetView(){if(this.presetBrowser.onPresetInteractive())this.presetBrowser.resetView();}
    function presetSave(){if(this.presetBrowser.onPresetInteractive())this.presetBrowser.onPresetSave();}
    function detailOriginal(){this.detailBrowser.view.original();}
    function detailMods(){this.detailBrowser.view.toggleMods();}
    function detailTags(){this.detailBrowser.view.toggleTags();}
    function detailFilter(){this.detailBrowser.view.toggleFilter();}
    function detailSearch(){Selection.setFocus(this.detailBrowser.view.ui.search);}
    function setMode(value)
    {
        this.finishKey=undefined;
        value=Number(value);if(this.modal!=undefined) this.closeDialog();this.endSliderDrag();this.flush();
        Selection.setFocus(null);this.bridge.textInput(false);
        // Presets / Camera keep the sculpt session; Sliders releases it.
        if(value==0)this.sculpt.leave();else if(this.mode==3&&value!=3)this.sculpt.hide();
        if(this.mode==1)this.presetBrowser.close();
        this.mode=value;this.status("");this.skillTip(-1);this.model.offset=0;this.model.selected=0;this.focusPanel=0;this.detailOffset=0;
        this.ui.settings._visible=this.mode==0||this.mode==2;this.ui.details._visible=false;
        var place=this.places[this.mode==0?"Sliders":"Camera"].settings;this.ui.settings._x=place.x;this.ui.settings._y=place.y;
        this.ui.settings.raceDescription._visible=false;this.ui.settings.raceDescriptionRule._visible=false;this.ui.settings.descriptionScroll._visible=false;
        this.showRaceSkills([]);
        this.ui.meshEditorHost._visible=this.mode==3;
        this.ui.settings.search._visible=this.mode==0;
        this.ui.settings.searchHint._visible=this.mode==0&&this.ui.settings.search.text=="";
        this.ui.settings.searchArt._visible=this.mode==0;this.ui.settings.filterButton._visible=this.mode==0;this.closeSettingsMenu();this.ui.settings.sectionBack._visible=false;
        if(this.mode==3&&!this.sculpt.enter()){var reason=this.ui.status.text;this.mode=0;this.setMode(0);this.status(reason);return;}
        if(this.mode==1){this.presets.browse();this.presetBrowser.open();}if(this.mode==2){this.camera.secondary=false;this.camera.enter();}
        // Apprentice: its lists (and translated names) even if its InitData came before this movie was ready.
        if(_global.LAM!=undefined)this.apprentice.init();
        this.bottomHints();this.refresh();
        if(this.introDone){this.panelIn(this.ui.settings,180,12);if(this.mode==1)this.panelIn(this.ui.detailHost,180,12);if(this.mode==3)this.panelIn(this.ui.meshEditorHost,180,12);}
    }
    function refresh()
    {
        if(!this.ready)return;
        this.renderCategories();this.renderModeTabs();this.updateModalAppearance();
        var chosen=this.apprentice.summary();openracemenu.Widgets.text(this.ui.identity,this.model.playerName+"    "+this.model.raceName+(chosen.length?"    "+chosen.join("    "):""));
        if(this.mode==0){if(this.leftList.active())this.leftList.render();else this.renderSliders();}else if(this.mode==1)this.presets.render();else if(this.mode==2)this.camera.render();else this.sculpt.render();
    }
    function renderCategories()
    {
        this.navigation.render();
    }
    // openrm.ini [Text]
    function textSetting(name){return this.bridge.api.plugins.OpenRaceMenuPreviews.Settings[name]==true;}
    // Rows of a list dialog: the selection follows the mouse.
    function hoverRow(clip,index)
    {
        if(this.modal.kind!="list"||clip._parent!=this.ui.dialog)return false;
        this.modal.selected=this.modal.offset+index;return true;
    }
    function renderModeTabs()
    {
        var labels=["Sliders","Presets","Camera","Sculpt"];
        for(var i=0;i<4;i++){
            var tab=this.ui.modeTabs["tab"+i];tab.hitArea=tab.hit;tab.hit._visible=false;
            // The part browser does not block the tabs: switching keeps the previewed part.
            openracemenu.Widgets.row(tab,labels[i],"",this.mode==i,(this.modal!=undefined&&this.modal.kind!="details")||(i==3&&this.bridge.chargen.bEnableSculpting!=true),this,"selectModeTab",i);
            if(this.textSetting("uppercaseTabs"))openracemenu.Widgets.upper(tab);
            // Only the active tab's label is white; the others are vanilla grey.
            tab.label.textColor=this.mode==i?0xFFFFFF:0x999999;
            // RaceMenu ModeTab: hover slides the tab down (authored distance), roll-out slides it back.
            tab.rowOver=tab.onRollOver;tab.rowOut=tab.onRollOut;tab.rowOutside=tab.onReleaseOutside;
            tab.tabIndex=i;
            tab.onRollOver=function(){this.rowOver();if(!this.disabled&&openracemenu.Widgets.interactive(this)){openracemenu.Widgets.slide(this,true);this.owner.tabWarning(this.tabIndex);}};
            tab.onRollOut=function(){this.rowOut();openracemenu.Widgets.slide(this,false);};
            tab.onReleaseOutside=function(){this.rowOutside();openracemenu.Widgets.slide(this,false);};
        }
    }
    // Warn before a tab discards the sculpt session.
    function tabWarning(index)
    {
        if(!this.sculpt.session||this.sculpt.history.length==0||index==this.mode)return;
        if(index==0)this.status("Sculpt history will be lost");
        else if(index==1)this.status("Loading a preset will erase sculpt history");
    }
    function selectModeTab(value){
        // From the part browser: close it like Back (keeps the previewed part), then switch.
        if(this.modal.kind=="details"){this.detailBrowser.view.cancel();if(this.modal!=undefined)return;}
        if(this.modal==undefined&&this.mode!=value)this.setMode(value);
    }
    function searchAppearance()
    {
        this.ui.settings.searchHint._visible=this.mode==0&&this.ui.settings.search.text==""&&Selection.getFocus()!=String(this.ui.settings.search);
    }
    function focusSearch()
    {
        if(this.modal.kind=="details"){this.detailSearch();return;}
        if(this.modal!=undefined){if(this.modal.kind=="list"&&this.ui.dialog.input._visible)Selection.setFocus(this.ui.dialog.input);return;}
        if(this.mode==1){this.presetSearch();return;}
        if(this.mode==0)Selection.setFocus(this.ui.settings.search);
    }
    function updateModalAppearance()
    {
        var alpha=this.modal.kind=="color"?this.modalAlpha:100;
        this.ui.navigation._alpha=alpha;this.ui.settings._alpha=alpha;
        this.sculpt.editor.ui.meshPanel._alpha=alpha;
    }
    var raceRows;var raceLine;var raceShown;
    function settingsPageSize(){return this.model.isChoice()?(this.raceRows==undefined?10:this.raceRows):20;}
    // The race list grows with the number of races, but always leaves six lines
    // of description below it (text ends where its field was authored to end, or above
    // the skill-bonus row when that reaches higher).
    function raceRowCount(races)
    {
        var field=this.ui.settings.raceDescription;
        if(this.raceLine==undefined){var old=field.text;openracemenu.Widgets.text(field,"Xg");this.raceLine=field.textHeight>0?field.textHeight+2:22;field.text=old;}
        var gaps=this.raceGaps();var first=openrm.Layout.home(this.ui.settings.row0).y;
        var fit=Math.floor((Math.min(gaps.end,this.raceSkillsTop()-6)-first-gaps.rule-gaps.text-6*this.raceLine-4)/openrm.Layout.step(this.ui.settings));
        return Math.max(1,Math.min(20,Math.min(races,fit)));
    }
    // Authored below a full row: rule to row, text to rule, and the end of the text.
    function raceGaps()
    {
        var panel=this.ui.settings;var rule=openrm.Layout.home(panel.raceDescriptionRule);var field=openrm.Layout.home(panel.raceDescription);
        return {rule:(rule.y-openrm.Layout.home(panel.row0).y)%openrm.Layout.step(panel),text:field.y-rule.y,end:field.y+field.h};
    }
    // The skill-bonus row keeps its authored distance to the bottom bar when the bar grows
    // (wrapped rows, fButtonScale). Returns its rule's y.
    function raceSkillsTop()
    {
        return openrm.Layout.home(this.ui.settings.raceSkillRule).y-(this.bottomRise||0);
    }
    // Like RaceMenu: every skill-bonus entry of the race record with a skill and a
    // non-zero bonus (vanilla races fill six of the seven), sorted by skill name.
    function raceBonuses(race)
    {
        var form;var result=[];
        if(race==undefined||race.formId==undefined)return result;
        for(var i=0;i<this.model.raceForms.length;i++)if(this.model.raceForms[i].formId==race.formId)form=this.model.raceForms[i];
        var names=["One-handed","Two-handed","Archery","Block","Smithing","Heavy armor","Light armor","Pickpocket","Lockpicking","Sneak","Alchemy","Speech","Alteration","Conjuration","Destruction","Illusion","Restoration","Enchanting"];
        for(var j=0;j<form.skillBonuses.length;j++){
            var b=form.skillBonuses[j];var index=Number(b.skill)-6;
            if(b.bonus!=0&&b.bonus!=undefined&&index>=0&&index<names.length)result.push({frame:index+1,name:names[index],bonus:Number(b.bonus)});
        }
        result.sortOn("name");
        return result;
    }
    // Authored skill icons with the signed bonus below ("+5", "+10"),
    // centred in the panel directly above the bottom bar.
    var raceSkills;
    function showRaceSkills(bonuses)
    {
        var panel=this.ui.settings;var count=Math.min(7,bonuses.length);
        // Seven authored slots; fewer are centred between the first and the last.
        var first=openrm.Layout.home(panel.skill0);var pitch=openrm.Layout.home(panel.skill1).x-first.x;var left=first.x+(7-count)*pitch/2;
        var top=this.raceSkillsTop();var drop=first.y-openrm.Layout.home(panel.raceSkillRule).y;this.raceSkills=bonuses;
        panel.raceSkillRule._visible=count>0;panel.raceSkillRule._y=top;this.skillTip(-1);
        for(var i=0;i<7;i++){
            var slot=panel["skill"+i];if(slot==undefined)continue;
            slot._visible=i<count;if(i>=count)continue;
            slot.owner=this;slot.index=i;slot.useHandCursor=false;
            slot.onRollOver=function(){this.owner.skillTip(this.index);};
            slot.onRollOut=slot.onReleaseOutside=function(){this.owner.skillTip(-1);};
            slot._x=left+i*pitch;slot._y=top+drop;slot.icon.gotoAndStop(bonuses[i].frame);
            openracemenu.Widgets.text(slot.value,(bonuses[i].bonus>0?"+":"")+bonuses[i].bonus);
        }
    }
    // Mouse over a race skill icon: its skill name in a small tooltip above it.
    function skillTip(index)
    {
        var panel=this.ui.settings;var tip=panel.skillTip;if(tip==undefined)return;
        var slot=panel["skill"+index];var bonus=this.raceSkills[index];
        if(index<0||slot==undefined||!slot._visible||bonus==undefined){tip._visible=false;return;}
        openracemenu.Widgets.text(tip.label,bonus.name);tip.label.textAutoSize="none";
        var place=openrm.Layout.home(tip);var text=openrm.Layout.home(panel.raceDescription);var pitch=openrm.Layout.home(panel.skill1).x-openrm.Layout.home(panel.skill0).x;
        var width=Math.ceil(tip.label.textWidth)+2*openrm.Layout.home(tip.label).x;tip.label._x=0;tip.label._width=width;tip.background._width=width;
        var centred=tip.label.getTextFormat();centred.align="center";tip.label.setTextFormat(centred);
        tip._x=Math.max(text.x,Math.min(text.x+text.w-width,slot._x+pitch/2-width/2));tip._y=slot._y+place.y-openrm.Layout.home(panel.skill0).y;tip._visible=true;
    }
    function renderRaceDescription(race,rowCount)
    {
        var panel=this.ui.settings;var field=panel.raceDescription;
        var visible=this.model.isChoice()&&race!=undefined&&String(race.description)!=""&&race.description!=undefined;
        var bonuses=this.model.category=="race"?this.raceBonuses(race):[];this.showRaceSkills(bonuses);
        field._visible=visible;panel.raceDescriptionRule._visible=visible;panel.descriptionScroll._visible=false;
        if(!visible){field.text="";this.raceShown=undefined;return;}
        var gaps=this.raceGaps();panel.raceDescriptionRule._y=openrm.Layout.home(panel.row0).y+rowCount*openrm.Layout.step(panel)+gaps.rule;
        field._y=panel.raceDescriptionRule._y+gaps.text;field._height=(bonuses.length?Math.min(gaps.end,this.raceSkillsTop()-6):gaps.end)-field._y;
        openracemenu.Widgets.text(field,race.description);
        if(this.raceShown!=race.name){field.scroll=1;this.raceShown=race.name;}
        var holder=panel.descriptionScroll;holder._y=field._y;holder._visible=true;holder.owner=this;
        holder.onScrollTo=function(offset){this.owner.scrollRaceDescription(offset+1-this._parent.raceDescription.scroll);};
        this.updateRaceScroll();
    }
    // Longer descriptions scroll line by line (SkyUI scrollbar or mouse wheel).
    function updateRaceScroll()
    {
        var panel=this.ui.settings;var field=panel.raceDescription;
        var shown=field.bottomScroll-field.scroll+1;var total=field.maxscroll+shown-1;
        openrm.ScrollBar.update(panel.descriptionScroll.scrollbar,field.scroll-1,shown,total,field._height);
    }
    function scrollRaceDescription(lines)
    {
        var field=this.ui.settings.raceDescription;
        field.scroll=Math.max(1,Math.min(field.maxscroll,field.scroll+lines));this.updateRaceScroll();
    }
    function overRaceDescription()
    {
        var panel=this.ui.settings;var field=panel.raceDescription;
        if(this.mode!=0||!this.model.isChoice()||!field._visible||field.maxscroll<=1)return false;
        var x=panel._xmouse;var y=panel._ymouse;return x>=field._x&&x<field._x+field._width+24&&y>=field._y&&y<field._y+field._height;
    }
    function renderSliders()
    {
        this.ui.details._visible=false;this.ui.settings.sectionBack._visible=false;this.searchAppearance();
        var rows=this.model.filtered();this.model.selected=Math.max(0,Math.min(this.model.selected,rows.length-1));
        if(this.model.isChoice())this.raceRows=this.raceRowCount(rows.length);
        var count=this.settingsPageSize();
        this.model.offset=Math.max(0,Math.min(this.model.offset,Math.max(0,rows.length-count)));
        var title="All";for(var i=0;i<this.model.categories.length;i++)if(this.model.categories[i].key==this.model.category)title=this.model.categories[i].name;
        openracemenu.Widgets.categoryTitle(this.ui.settings.title,title);
        for(var j=0;j<rows.length;j++) {
            rows[j].display=this.model.isChoice()?"":openracemenu.Widgets.number(rows[j].value);
            rows[j].equipped=this.model.isChoice()&&rows[j].active==true;
            rows[j].tint=this.colors.sliderTint(rows[j]);
            rows[j].browsable=!rows[j].addon&&rows[j].step!=undefined&&this.bridge.canBrowseParts(rows[j],this.sliderInfo(rows[j]));
            // Mask sliders (War Paint, Dirt ...): the browser with the race's masks; the
            // colour stays on the matching colour slider.
            if(!this.model.isChoice()&&this.colors.browsableMask(rows[j])&&this.detailBrowser.masks(rows[j]).length>0){rows[j].tint=undefined;rows[j].browsable=true;}
        }
        openracemenu.Widgets.hideRows(this.ui.settings,20);
        openracemenu.Widgets.list(this.ui.settings,rows,this.model.offset,count,this.focusPanel==0?this.model.selected:-1,this,"selectSlider");
        this.renderRaceDescription(rows[this.model.selected],Math.min(count,rows.length-this.model.offset));
        var s=rows[this.model.selected];this.activeSlider=s;
        // The selected part's plugin and name in the status box.
        if(s!=undefined&&!this.model.isChoice()&&!s.addon){var info=this.sliderInfo(s);if(info.partName!=undefined)this.status(this.bridge.nativeCall("GetModName",[info.formId])+" ("+info.partName+")");}
    }
    function sliderInfo(s)
    {
        if(s.infoValue!=s.value){s.info=s.value<0?undefined:this.bridge.nativeCall("GetSliderData",[s.id,s.value]);s.infoValue=s.value;}
        return s.info;
    }
    function focusSlider(s)
    {
        if(s==undefined)return;
        var rows=this.model.filtered();
        for(var i=0;i<rows.length;i++)if(rows[i]==s){this.model.selected=i;break;}
        this.focusPanel=0;this.refresh();
    }
    function selectSlider(s)
    {
        if(s==undefined)return;
        this.focusSlider(s);
        if(this.model.category=="race") {
            this.endSliderDrag();this.flush();this.presets.cancelSync();this.colors.clearTextureColors();this.pendingRace=true;
            this.bridge.game("ChangeRace",[s.index,-1]);
            for(var j=0;j<this.model.races.length;j++)this.model.races[j].active=this.model.races[j]==s;
            this.refresh();return;
        }
        if(this.model.isChoice()){this.apprentice.choose(s);return;}
    }
    function editSlider(s){if(s!=undefined&&s.step!=undefined)this.editNumber(s.name,s.value,s.min,s.max,s.step,this,"acceptSlider",s);}
    function adjustSlider(direction)
    {
        if(this.mode==3){this.sculpt.adjustProperty(direction);return;}
        if(this.modal!=undefined||this.mode!=0||this.focusPanel!=0||this.model.isChoice()||this.activeSlider==undefined)return;
        var old=this.activeSlider.value;this.changeSlider(this.activeSlider,this.activeSlider.value+direction*this.activeSlider.step);
        if(this.activeSlider.value!=old)this.sound("UIMenuFocus");
    }
    function acceptSlider(value,s) {
        // A host reload can retire the slider while numeric entry has focus.
        for(var i=0;i<this.model.sliders.length;i++)if(this.model.sliders[i]==s){this.changeSlider(s,value);return;}
    }
    function changeSlider(s,value)
    {
        if(s==undefined)return;
        if(!this.colors.sliderAllowed(s,openracemenu.Model.quantize(s,value))){this.endSliderDrag();this.refresh();return;}
        s.value=openracemenu.Model.quantize(s,value);
        // Flush a different slider before replacing the debounce record.
        if(this.pending!=undefined&&this.pending.key!=s.key)this.flush();
        this.pending=s;if(this.timer==undefined)this.timer=setInterval(this,"flush",30);this.refresh();
    }
    function flush()
    {
        clearInterval(this.timer);this.timer=undefined;
        if(this.pending==undefined)return;
        var s=this.pending;this.pending=undefined;
        this.colors.changingSlider(s);
        if(!s.addon)this.bridge.game(s.callback,[s.value,s.id]);
        // Native changes also notify Papyrus so it sends the updated hair/tint
        // colors back through RSM_AddTints, just as addon sliders notify it.
        this.bridge.event("RSM_SliderChange",s.callback,s.value);
    }
    function detailAction(d)
    {
        var s=this.activeSlider;
        if(d.action=="category")this.showCategories();
        else if(d.action=="changed"){this.model.modifiedOnly=!this.model.modifiedOnly;this.model.offset=0;this.refresh();}
        else if(d.action=="value")this.editSlider(s);
        else if(d.action=="minus")this.changeSlider(s,s.value-s.step);
        else if(d.action=="plus")this.changeSlider(s,s.value+s.step);
        else if(d.action=="reset")this.changeSlider(s,s.initial);
        else if(d.action=="parts")this.browseParts(s);
        else if(d.action=="colors")this.chooseCategory({key:"colors:face"});
        else if(d.action=="dyes")this.chooseCategory({key:"dyes"});
        else if(d.action=="sculpt")this.setMode(3);
        else if(d.action=="presets")this.setMode(1);
        else if(d.action=="camera")this.setMode(2);
        else if(d.action=="raceInfo")this.raceInfo(s);
        else if(d.action=="copy")this.bridge.event("RSM_RequestSaveClipboard","",0);
        else if(d.action=="paste")this.bridge.event("RSM_RequestLoadClipboard","",0);
    }
    function raceInfo(race)
    {
        var rows=[];var form;
        for(var i=0;i<this.model.raceForms.length;i++)if(race.formId!=undefined&&this.model.raceForms[i].formId==race.formId)form=this.model.raceForms[i];
        var skills=["One-handed","Two-handed","Archery","Block","Smithing","Heavy armor","Light armor","Pickpocket","Lockpicking","Sneak","Alchemy","Speech","Alteration","Conjuration","Destruction","Illusion","Restoration","Enchanting"];
        for(var j=0;j<form.skillBonuses.length;j++){var b=form.skillBonuses[j];if(b.bonus>0)rows.push({name:skills[b.skill-6]==undefined?"Skill "+b.skill:skills[b.skill-6],display:"+"+b.bonus,disabled:true});}
        for(var k=0;k<form.spells.length;k++)rows.push({name:form.spells[k].spellName==undefined?form.spells[k].fullName:form.spells[k].spellName,display:"Ability",disabled:true});
        for(var n=0;n<form.shouts.length;n++)rows.push({name:form.shouts[n].fullName,display:"Shout",disabled:true});
        this.showList(race.name,rows,this,"noop",race.description);
    }
    function noop(){}
    function showCategories(){this.showList("Categories",this.categoryEntries(),this,"chooseCategory","");}
    function categoryEntries(){var entries=this.model.categories.slice();var groups=this.colors.categoryGroups();for(var g=0;g<groups.length;g++)entries.push({key:"colors:"+groups[g],name:this.colors.groupName(groups[g])});entries.push({key:"dyes",name:"Equipment dyes",disabled:this.bridge.nioverride==undefined});return entries;}
    function chooseCategory(d){
        if(d.disabled)return;this.endSliderDrag();this.flush();this.status("");
        if(this.modal!=undefined)this.closeDialog();if(this.mode!=0)this.setMode(0);
        Selection.setFocus(null);this.bridge.textInput(false);if(this.model.category!=d.key)this.sound("UIMenuPrevNext");this.model.category=d.key;this.model.offset=0;this.model.selected=0;this.focusPanel=0;
        if(String(d.key).substr(0,7)=="colors:")this.colors.show(String(d.key).substr(7));else if(d.key=="dyes")this.dyes.show();
        else {this.ui.settings.search.text=this.model.query;this.refresh();}
    }
    function cycleCategory(delta)
    {
        var entries=this.categoryEntries();var i=0;for(var j=0;j<entries.length;j++)if(entries[j].key==this.model.category)i=j;
        for(var n=0;n<entries.length;n++){i=(i+delta+entries.length)%entries.length;if(!entries[i].disabled){this.chooseCategory(entries[i]);return;}}
    }
    function browseParts(s)
    {
        this.detailBrowser.open(s);
    }
    function showList(title,items,scope,method,message)
    {
        if(this.textEntry.active)this.closeDialog();
        if(this.modal.kind=="color"||this.modal.kind=="details")this.closeDialog();
        Selection.setFocus(null);this.bridge.textInput(false);
        this.modal={title:title,items:items,filtered:items,offset:0,selected:0,pageSize:8,scope:scope,method:method,kind:"list"};
        this.sculpt.endGesture();this.ui.meshCursor._visible=false;this.ui.dialog._visible=true;this.ui.meshHint._visible=false;this.ui.dialog.input._visible=true;this.ui.dialog.input.text="";this.ui.dialog.input.restrict=null;
        this.ui.dialog.input.maxChars=256;this.ui.dialog.input.owner=this;
        this.ui.dialog.input.onChanged=function(){this.owner.filterDialog(this.text);};
        this.ui.dialog.input.onSetFocus=function(){this.owner.bridge.textInput(true);this.owner.ui.dialog.inputHint._visible=false;};
        this.ui.dialog.input.onKillFocus=function(){this.owner.bridge.textInput(false);this.owner.layoutDialog();};
        openracemenu.Widgets.title(this.ui.dialog.title,title);openracemenu.Widgets.text(this.ui.dialog.message,message==undefined?"":message);
        openracemenu.Widgets.row(this.ui.dialog.accept,"Select","",false,false,this,"acceptDialog");
        openracemenu.Widgets.row(this.ui.dialog.cancel,"Back","",false,false,this,"closeDialog");
        this.renderDialog();this.bottomHints();if(this.mode==3)this.sculpt.render();
    }
    function filterDialog(query)
    {
        if(this.modal==undefined||this.modal.kind!="list")return;
        var items=[];query=query.toLowerCase();
        for(var i=0;i<this.modal.items.length;i++) {
            var d=this.modal.items[i];var haystack=String(d.name)+" "+String(d.source)+" "+String(d.tags);
            if(haystack.toLowerCase().indexOf(query)>=0)items.push(d);
        }
        this.modal.filtered=items;this.modal.offset=0;this.modal.selected=0;this.renderDialog();
    }
    function renderDialog()
    {
        if(this.modal==undefined||this.modal.kind=="color"||this.modal.kind=="nativeConfirm"||this.modal.kind=="applying"||this.textEntry.active)return;
        openracemenu.Widgets.hideRows(this.ui.dialog,12);
        this.ui.dialog.scrollbar._visible=false;
        if(this.modal.kind=="list")openracemenu.Widgets.list(this.ui.dialog,this.modal.filtered,this.modal.offset,this.modal.pageSize,this.modal.selected,this,"pickDialog");
        this.layoutDialog();
    }
    function layoutDialog()
    {
        var m=this.modal;if(m==undefined||m.kind=="color"||m.kind=="nativeConfirm"||m.kind=="applying")return;
        var d=this.ui.dialog;var list=m.kind=="list";var search=list&&m.items.length>m.pageSize;
        var input=search||m.kind=="input"||m.kind=="number"||m.kind=="name";
        // Authored: one frame per kind with its width, side margins and the distances around
        // the buttons. Heights follow the content; the dialog stays centred on its place. A
        // scrolling list gets 16 px more so the SkyUI scrollbar sits beside the rows.
        var base=this.dialogPlaces.List.background;var place=openrm.Layout.home(d);
        var width=this.dialogPlaces[list?"List":m.kind=="confirm"?"Confirm":"Input"].background.w+(list&&m.filtered.length>m.pageSize?16:0);
        var title=openrm.Layout.home(d.title);var message=openrm.Layout.home(d.message);var back=openrm.Layout.home(d.inputBackground);var entry=openrm.Layout.home(d.input);
        var accept=openrm.Layout.home(d.accept);var cancel=openrm.Layout.home(d.cancel);var rule=openrm.Layout.home(d.footerRule);var bar=openrm.Layout.home(d.scrollbar);
        var inner=width-2*title.x;var step=openrm.Layout.step(d);
        d.title._width=inner;d.titleRule._width=inner;
        d.message._width=inner;d.message._height=message.h;d.message.textAutoSize="none";
        d.message._visible=d.message.text!="";
        var y=message.y;
        if(d.message._visible){d.message._y=y;d.message._height=Math.min(message.h,Math.ceil(d.message.textHeight)+6);y+=d.message._height+10;}
        d.input._visible=d.inputBackground._visible=input;
        d.inputHint._visible=search&&d.input.text==""&&Selection.getFocus()!=String(d.input);
        if(input){
            d.inputBackground._y=y;d.inputBackground._width=inner;
            d.input._y=d.inputHint._y=y+entry.y-back.y;d.input._width=d.inputHint._width=width-2*entry.x;y+=back.h+12;
        }
        if(list){
            for(var i=0;i<12;i++)d["row"+i]._y=y+i*step;
            d.scrollbar._x=bar.x+width-base.w;d.scrollbar._y=y;
            y+=Math.min(m.pageSize,search?m.items.length:m.filtered.length)*step;
        }
        d.position._visible=list&&(search||m.filtered.length==0);
        if(d.position._visible){d.position._y=y+4;d.position._width=inner;y+=step;}
        d.footerRule._y=y+10;d.footerRule._width=inner;
        d.accept._y=d.cancel._y=y+10+accept.y-rule.y;d.cancel._x=cancel.x+width-base.w;
        d.background._width=width;d.background._height=y+10+base.h-rule.y;
        d._x=place.x+(base.w-width)/2;d._y=place.y+(base.h-d.background._height)/2;
    }
    function pickDialog(item)
    {
        if(this.modal==undefined||item.disabled)return;
        var callback=this.modal;callback.scope[callback.method](item);
    }
    function inputDialog(title,value,scope,method,context,maxChars)
    {
        if(this.modal!=undefined)this.closeDialog();this.sculpt.endGesture();
        this.modal={kind:"input",title:title,scope:scope,method:method,context:context};
        this.ui.dialog._visible=false;this.textEntry.open(title,value,"",maxChars==undefined?0:maxChars,null);
        if(this.mode==3)this.sculpt.render();
    }
    function editNumber(title,value,min,max,step,scope,method,context)
    {
        this.inputDialog(title,value,scope,method,context);this.modal.kind="number";this.modal.min=min;this.modal.max=max;this.modal.step=step;
        this.textEntry.open(title,value,"Range "+min+" to "+max+"   /   step "+step,0,"0-9.\\-");
    }
    // Single-button Skyrim message box for information (no decision).
    function notice(title,message){this.confirm(title,message,this,"noop",undefined,true);}
    function confirm(title,message,scope,method,context,single)
    {
        if(this.modal!=undefined)this.closeDialog();this.endSliderDrag();this.sculpt.endGesture();
        Selection.setFocus(null);this.bridge.textInput(false);this.ui.dialog._visible=false;
        var plugin=this.bridge.api.plugins.OpenRaceMenuPreviews;
        var token=++this.confirmationToken;this.root.ormConfirmationReply=undefined;
        if(typeof plugin.ShowConfirmation!="function"||(single==true?plugin.ShowConfirmation(openracemenu.Widgets.tr(title),openracemenu.Widgets.tr(message),token,true):plugin.ShowConfirmation(openracemenu.Widgets.tr(title),openracemenu.Widgets.tr(message),token))!==true){this.status("Skyrim confirmation unavailable; update OpenRaceMenuPreviews");return;}
        this.modal={kind:"nativeConfirm",scope:scope,method:method,context:context,token:token};
        this.confirmationTimer=setInterval(this,"confirmationReply",16);
    }
    function confirmationReply()
    {
        var m=this.modal;var reply=this.root.ormConfirmationReply;
        if(m.kind!="nativeConfirm"||reply.token!=m.token)return;
        this.root.ormConfirmationReply=undefined;this.closeDialog(true);
        if(reply.accepted===true)m.scope[m.method](m.context);
    }
    function acceptDialog()
    {
        if(this.modal==undefined)return;
        if(this.modal.kind=="nativeConfirm"||this.modal.kind=="applying")return;
        if(this.modal.kind=="color"){this.colors.pickerView().apply();return;}
        if(this.modal.kind=="details"){this.detailBrowser.view.primary();return;}
        var m=this.modal;if(m.kind=="list"){if(m.filtered.length)this.pickDialog(m.filtered[m.selected]);return;}
        var value=this.textEntry.active?this.textEntry.value():this.ui.dialog.input.text;
        if(this.textEntry.active&&!this.textEntry.ui.entry.GetValidName())return;
        if(m.kind=="number") {
            var n=Number(value);if(value==""||isNaN(n)||!isFinite(n)){this.status("Enter a valid number");return;}
            value=openracemenu.Model.quantize({min:m.min,max:m.max,step:m.step,value:m.min},n);
        }
        this.closeDialog(true);m.scope[m.method](m.kind=="confirm"?m.context:value,m.context);
    }
    function closeDialog(accepted)
    {
        var m=this.modal;this.modal=undefined;this.ui.dialog._visible=false;this.ui.dialog.input._visible=true;
        if(m.kind=="nativeConfirm"){
            clearInterval(this.confirmationTimer);this.confirmationTimer=undefined;this.root.ormConfirmationReply=undefined;
            var plugin=this.bridge.api.plugins.OpenRaceMenuPreviews;if(typeof plugin.CancelConfirmation=="function")plugin.CancelConfirmation();
        }
        if(m.kind=="applying"&&!accepted)this.presets.application.cancel();
        if(this.textEntry.active)this.textEntry.close();
        if(m.kind=="color")this.colors.closePicker(accepted);
        if(m.kind=="details")this.detailBrowser.close(accepted);
        if(m.kind=="details")this.bottomHints();
        Selection.setFocus(null);this.bridge.textInput(false);
        this.ui.meshHint._visible=this.mode==3;
        this.ui.meshCursor._visible=this.mode==3&&this.focusPanel==2&&!this.sculpt.livePreview;
        if(this.mode==1)this.bottomHints();
        if(!accepted&&m.cancelScope!=undefined)m.cancelScope[m.cancelMethod]();
        if(m.kind=="name"){this.nameEnabled=false;this.nameConfigured=false;if(!accepted)this.bridge.game("ChangeName",[]);}
        if(this.mode==3)this.sculpt.render();this.updateModalAppearance();this.renderModeTabs();if(this.leftList.active())this.leftList.render();
    }
    function done(){if(this.modal!=undefined){this.acceptDialog();return;}this.flush();this.sculpt.endGesture();this.nameEnabled=false;this.nameConfigured=false;Selection.setFocus(null);this.bridge.textInput(false);this.bridge.game("ConfirmDone",[]);}
    function back(){if(this.modal==undefined&&this.leftList.active()){this.leftList.back();return;}// Part browser: Tab / Esc / B keeps the current selection (R restores the original).
        if(this.modal.kind=="details"){this.detailBrowser.view.cancel();return;}if(this.modal!=undefined){this.closeDialog();return;}if(this.mode==3&&this.focusPanel==2){this.sculpt.endGesture();this.focusPanel=0;this.refresh();return;}if(this.mode!=0)this.setMode(0);}
    function status(message){openracemenu.Widgets.text(this.ui.status,message);this.layoutStatus();}
    // Bottom-right box on the search bar frame; it grows to the left with the text.
    function layoutStatus()
    {
        var field=this.ui.status;var back=this.ui.statusBack;if(back==undefined)return;
        // The text ends at the right edge of its authored field; the frame's arrow end keeps
        // its authored distance to the text and the rest runs past the screen edge. Sculpt
        // has a frame of its own (above Back to sliders); the text keeps its place in the frame,
        // because Skyrim does not move the text field with the timeline.
        var home=this.places.Sliders;var text=home.status;var frame=this.places[this.mode==3?"Sculpt":"Sliders"].statusBack;var rise=this.bottomRise!=undefined?this.bottomRise:0;
        field._x=text.x;field._y=text.y+frame.y-home.statusBack.y-rise;back._y=frame.y-rise;
        back._visible=field.text!=""&&field.text!=undefined;
        if(back._visible)back._x=frame.x+text.w-Math.min(text.w,field.textWidth+6);
    }
    // Sliders settings button (SkyUI ColumnSelectButton) and its ColumnToggleList dropdown:
    // the options of the former details panel.
    var settingsRows;var settingsCursor;var settingsListener;
    function setupSettingsMenu()
    {
        var button=this.ui.settings.filterButton;var menu=this.ui.settings.filterMenu;if(button==undefined||menu==undefined)return;
        button.owner=this;button.useHandCursor=false;button.gotoAndStop("up");
        button.onRollOver=function(){this.gotoAndStop("over");};button.onRollOut=function(){this.gotoAndStop("up");};
        button.onPress=function(){this.gotoAndStop("down");};button.onReleaseOutside=function(){this.gotoAndStop("up");};
        button.onRelease=function(){this.gotoAndStop("over");this.owner.toggleSettingsMenu();};
        menu._visible=false;
        this.settingsListener={owner:this,onMouseDown:function(){var o=this.owner;var mm=o.ui.settings.filterMenu;
            if(mm._visible&&!mm.hitTest(_root._xmouse,_root._ymouse,true)&&!o.ui.settings.filterButton.hitTest(_root._xmouse,_root._ymouse,true))o.closeSettingsMenu();}};
        Mouse.addListener(this.settingsListener);
    }
    function settingsMenuOpen(){return this.ui.settings.filterMenu._visible==true;}
    function toggleSettingsMenu(){if(this.settingsMenuOpen())this.closeSettingsMenu();else{this.settingsCursor=-1;this.ui.settings.filterMenu._visible=true;this.renderSettingsMenu();}}
    function closeSettingsMenu(){this.ui.settings.filterMenu._visible=false;}
    function renderSettingsMenu()
    {
        this.settingsRows=[{label:"Changed only",action:"changed",on:this.model.modifiedOnly==true}];
        var menu=this.ui.settings.filterMenu;var rows=this.settingsRows;var width=openrm.Layout.dropdown(menu,rows.length,false);
        for(var k=0;k<6;k++){
            var row=menu["row"+k];var d=rows[k];row._visible=d!=undefined;if(d==undefined)continue;
            row.gotoAndStop(d.on?"on":"off");openracemenu.Widgets.text(row.textField,d.label);openrm.Layout.dropdownRow(row,width);
            row.textField._alpha=d.disabled?40:100;
            row.selectIndicator._visible=!d.disabled&&k==this.settingsCursor;
            row.owner=this;row.index=k;row.useHandCursor=false;
            row.onRollOver=function(){this.owner.settingsCursor=this.index;this.owner.renderSettingsMenu();};
            row.onRelease=function(){this.owner.activateSettingsMenu(this.index);};
        }
    }
    function activateSettingsMenu(index)
    {
        var d=this.settingsRows[index];if(d==undefined||d.disabled)return;
        if(d.action!="changed")this.closeSettingsMenu();
        this.detailAction({action:d.action});
        if(this.settingsMenuOpen())this.renderSettingsMenu();
    }
    function scrollSettings(offset)
    {
        if(this.leftList.active()){this.leftList.current().offset=offset;this.leftList.render();return;}
        if(this.mode==0){this.model.offset=offset;this.refresh();}
        else if(this.mode==1&&this.presets.files!=undefined){this.presets.offset=offset;this.presets.render();}
    }
    function wheel(delta)
    {
        if(this.modal.kind=="details"){this.detailBrowser.view.wheel(delta);return;}
        if(this.modal.kind=="color")return;
        if(this.modal!=undefined) {if(this.modal.kind=="list"){this.modal.offset=Math.max(0,Math.min(this.modal.offset-delta*3,Math.max(0,this.modal.filtered.length-this.modal.pageSize)));this.renderDialog();}return;}
        if(this.mode==0&&this.pointerIn(this.ui.navigation,this.root._xmouse,this.root._ymouse)){this.navigation.scroll(delta);return;}
        if(this.overRaceDescription()){this.scrollRaceDescription(-delta);return;}
        if(this.mode==3){this.sculpt.wheel(delta);return;}
        if(this.leftList.active()){this.leftList.scroll(delta);return;}
        if(this.mode==0) {this.model.offset=Math.max(0,this.model.offset-delta*3);this.refresh();}
        else if(this.mode==1)this.presetBrowser.wheel(delta);else this.camera.zoom(delta);
    }
    function startSliderDrag(clip,data){this.endSliderDrag();this.dragSlider={clip:clip,data:data};this.dragValue();this.dragTimer=setInterval(this,"dragValue",16);}
    function dragValue(){if(this.dragSlider!=undefined){var c=this.dragSlider.clip;var s=this.dragSlider.data;var value=openracemenu.Model.quantize(s,s.min+(s.max-s.min)*openrm.Layout.dragged(c));if(value!=s.value)this.changeSlider(s,value);}}
    function endSliderDrag(){clearInterval(this.dragTimer);this.dragTimer=undefined;if(this.dragSlider!=undefined){this.dragValue();this.dragSlider=undefined;this.flush();}}
    function mouseMove(){if(this.dragSlider!=undefined)this.dragValue();}
    function mouseUp(){this.endSliderDrag();if(this.sculpt.controlButton==undefined)this.sculpt.endGesture();}
    // The native input filter asks before RaceSexMenu handles a mouse event.
    // Bounds come from the authored clips, including empty panel space.
    function pointerIn(clip,x,y)
    {
        if(clip==undefined||!clip._visible||typeof clip.getBounds!="function")return false;
        var bounds=clip.getBounds(this.root);
        return x>=bounds.xMin&&x<=bounds.xMax&&y>=bounds.yMin&&y<=bounds.yMax;
    }
    function blocksCharacterLook(x,y)
    {
        if(this.disposed)return false;
        if(!this.ready||this.textEntry.active)return true;
        // Colour picker and part browser leave the character free to rotate
        // outside their own panel, as RaceMenu does; other dialogs stay modal.
        if(this.modal.kind=="color")return y>=this.barTop()+2||this.pointerIn(this.ui.colorPickerHost,x,y);
        if(this.modal.kind=="details")return y>=this.barTop()+2||this.pointerIn(this.ui.detailHost,x,y);
        if(this.modal!=undefined)return true;
        if(this.mode==1)return true;
        if(y>=this.barTop()+2)return true;
        for(var i=0;i<4;i++)if(this.pointerIn(this.ui.modeTabs["tab"+i],x,y))return true;
        if(this.pointerIn(this.ui.navigation,x,y)||this.pointerIn(this.ui.settings,x,y)||this.pointerIn(this.ui.details,x,y))return true;
        if(this.mode==3){
            var view=this.sculpt.editor.ui;
            if(view==undefined)return true;
            if(this.pointerIn(view.meshPanel,x,y)||this.pointerIn(view.tools,x,y)||
                this.pointerIn(view.parts,x,y)||this.pointerIn(view.preview,x,y)||
                this.pointerIn(view.close,x,y))return true;
            var hint=view.hint;if(x>=hint._x&&x<=hint._x+hint._width&&y>=hint._y&&y<=hint._y+hint._height)return true;
        }
        return false;
    }
    // Native input hook: right stick while the preset preview is shown. True consumes it.
    function thumbstick(x,y,left)
    {
        if(this.disposed||!this.ready||this.textEntry.active)return false;
        // Left stick: only the colour picker's active colour field takes it (diagonal moves).
        if(left){if(this.modal.kind!="color")return false;var picker=this.colors.pickerView();return picker.ready==true&&picker.stick(x,y)==true;}
        if(this.mode!=1||this.modal!=undefined)return false;
        return this.presetBrowser.stick(x,y);
    }
    function navigate(delta)
    {
        if(this.modal.kind=="color"){var picker=this.colors.pickerView();picker.select((picker.selected+delta+7)%7);return;}
        if(this.modal!=undefined){if(this.modal.kind=="list"){this.modal.selected=Math.max(0,Math.min(this.modal.filtered.length-1,this.modal.selected+delta));this.modal.offset=Math.max(0,Math.min(this.modal.selected,Math.max(0,this.modal.filtered.length-this.modal.pageSize)));this.renderDialog();}return;}
        if(this.mode==1){this.presetBrowser.navigate(delta);return;}
        if(this.leftList.active()){this.leftList.navigate(delta);return;}
        if(this.focusPanel==1){var panel=this.mode==3?this.ui.parts:this.ui.details;var count=0;for(var i=0;i<15;i++)if(panel["row"+i]._visible)count=i+1;this.detailOffset=Math.max(0,Math.min(count-1,this.detailOffset+delta));this.refresh();return;}
        if(this.mode==0){var rows=this.model.filtered();var count=this.settingsPageSize();var before=this.model.selected;this.model.selected=Math.max(0,Math.min(rows.length-1,this.model.selected+delta));if(this.model.selected!=before)this.sound("UIMenuFocus");if(this.model.selected<this.model.offset)this.model.offset=this.model.selected;if(this.model.selected>=this.model.offset+count)this.model.offset=this.model.selected-count+1;this.refresh();}
        else if(this.mode==1)this.presets.navigate(delta);else if(this.mode==2)this.camera.navigate(delta);else this.sculpt.navigate(delta);
    }
    function editingText()
    {
        if(this.textEntry.active)return true;
        if(this.mode==1&&this.presetBrowser.editing())return true;
        var focused=Selection.getFocus();
        return focused!=null&&((this.ui.settings.search._visible&&focused==String(this.ui.settings.search))||
            (this.modal!=undefined&&this.ui.dialog.input._visible&&focused==String(this.ui.dialog.input)));
    }
    // Game control, or its F5/F9 key when a custom control map leaves it unbound.
    function quickControl(name,key){if(this.platform!=0)return {name:name,context:0};var mapped=this.bridge.mappedKey(name);return {keyCode:mapped>=0?mapped:key};}
    function onInput(event){return this.handleInput(event.details,[]);}
    function handleInput(details,path)
    {
        if(this.disposed||details==undefined||details.ormHandledBy==this)return true;
        // FocusHandler may also forward this same InputDetails to the root.
        details.ormHandledBy=this;
        var code=this.bridge.keyCode(details);
        // RaceMenu resolves its keys from the game's control map.
        var control=this.bridge.control(details);details.ormControl=control;
        if(this.modal.kind=="nativeConfirm"||this.modal.kind=="applying")return true;
        var editing=this.editingText();
        if(details.value=="keyUp"){
            delete this.heldKeys[code];
            if(control=="Sprint"){this.sculpt.secondary(false);if(this.platform==0)this.camera.secondaryKey(false);}
            // Home / End set a slider to its minimum / maximum on release.
            if(!editing&&this.modal==undefined&&this.mode==0&&this.focusPanel==0&&!this.leftList.active()&&(details.navEquivalent==gfx.ui.NavigationCode.HOME||details.navEquivalent==gfx.ui.NavigationCode.END)){
                var edge=this.activeSlider;if(edge!=undefined&&edge.step!=undefined&&!this.model.isChoice())this.changeSlider(edge,details.navEquivalent==gfx.ui.NavigationCode.HOME?edge.min:edge.max);return true;
            }
            if(code==70&&this.searchShortcut){this.searchShortcut=false;this.focusSearch();return true;}
        }
        // Controller: X is Done, and the game opens its Done dialog on X by itself; a
        // second request from here would open it twice.
        if(this.platform!=0&&control=="Ready Weapon")return true;
        // The part browser keeps its shown part and Done follows, like everywhere else.
        var browsing=this.modal.kind=="details"&&!this.detailBrowser.view.editing();
        if(!editing&&(this.modal==undefined||browsing)&&(control=="Ready Weapon"||details.navEquivalent==gfx.ui.NavigationCode.START)){
            // Finish on release. The opening press/hold must not also reach
            // the newly opened native message box as a confirmation input.
            var token=control=="Ready Weapon"?"keyboard":"controller";
            if(details.value=="keyDown")this.finishKey=token;
            else if(details.value=="keyUp"&&this.finishKey==token){this.finishKey=undefined;if(this.modal.kind=="details")this.closeDialog(true);this.done();}
            return true;
        }
        if(!editing&&this.modal==undefined&&this.mode==1&&code==69){
            if(details.value=="keyDown")this.presetApplyKey=true;
            else if(details.value=="keyUp"&&this.presetApplyKey){this.presetApplyKey=false;this.presetApply();}
            return true;
        }
        // Focus on release: the triggering F must not become search text.
        if(details.value=="keyDown"&&code==70&&(Key.isDown(17)||this.heldKeys[17]!=undefined)&&this.modal.kind!="color"&&!this.textEntry.active){this.searchShortcut=true;Selection.setFocus(null);this.bridge.textInput(false);return true;}
        if(this.textEntry.active)return this.textEntry.handleInput(details,code);
        if(this.modal.kind=="details"){
            if(code!=undefined&&details.value!="keyUp"){
                var ownedDetail=this.heldKeys[code];
                if(details.value=="keyDown"&&ownedDetail!=undefined)return true;
                if(details.value=="keyHold"&&ownedDetail!=undefined&&ownedDetail!=details.code)return true;
                this.heldKeys[code]=details.code;
            }
            if(this.platform!=0&&details.value!="keyUp"){
                var detailPadKey=this.bridge.fixedPad(details);
                if(detailPadKey=="L1"||detailPadKey=="R1"){this.detailBrowser.handleInput({value:details.value,code:detailPadKey=="L1"?33:34},detailPadKey=="L1"?33:34);return true;}
                if(control=="Wait"&&!this.detailBrowser.view.editing()){if(details.value=="keyDown")this.detailOriginal();return true;}
            }
            if(browsing&&this.viewKey(details,control))return true;
            this.detailBrowser.handleInput(details,code);return true;
        }
        if(this.modal.kind=="color"){
            if(code!=undefined&&details.value!="keyUp"){
                var owned=this.heldKeys[code];
                if(details.value=="keyDown"&&owned!=undefined)return true;
                if(details.value=="keyHold"&&owned!=undefined&&owned!=details.code)return true;
                this.heldKeys[code]=details.code;
            }
            if(details.value!="keyUp"&&this.colors.pickerView().editing()==undefined&&(this.zoomKey(code)||this.viewKey(details,control)))return true;
            details.ormPad=this.bridge.fixedPad(details);var dpad=this.bridge.scanCode(details);details.ormDpad=dpad>=266&&dpad<=269;
            this.colors.handleInput(details,code);return true;
        }
        // Fixed controller buttons, never remapped: LT / RT change the mode, LB / RB the
        // category (Sliders), the preset context (Presets) or the mesh zoom (Sculpt).
        var pad=this.bridge.fixedPad(details);
        if(pad!=undefined&&this.modal==undefined&&!editing&&!this.textEntry.active){
            if(details.value=="keyUp")return true;
            var padRepeat=details.value=="keyHold";var padDir=pad=="R1"||pad=="R2"?1:-1;
            if(pad=="L2"||pad=="R2"){if(!padRepeat)this.switchMode(padDir);}
            else if(this.mode==0){if(!padRepeat)this.cycleCategory(padDir);}
            else if(this.mode==1){if(!padRepeat)this.presetContext();}
            else if(this.mode==3){if(!padRepeat)this.cycleFocus(padDir);}
            return true;
        }
        if(details.navEquivalent=="gamepad_L3"&&details.value=="keyUp"){this.sculpt.secondary(false);return true;}
        var globalKey=code==33||code==34||code==112||code==113||code==114||code==115;
        if(this.modal==undefined&&this.mode==3&&this.focusPanel==2&&!globalKey){
            var n=details.navEquivalent;
            if(n=="up"||n=="down"||n=="left"||n=="right"||n=="enter"||n=="gamepad_A"||n=="gamepad_X"||n=="gamepad_Y"||n=="gamepad_L3"){this.sculpt.controller(n,details.value);return true;}
        }
        if(!Shared.GlobalFunc.IsKeyPressed(details,true))return true;
        var nav=details.navEquivalent;
        // CLIK maps Space to ENTER, and Skyrim can map E there too. Only the
        // actual Enter key (or controller accept) finishes a text field.
        if(editing){if(code==13||nav==gfx.ui.NavigationCode.GAMEPAD_A||(code==undefined&&nav==gfx.ui.NavigationCode.ENTER)){Selection.setFocus(null);this.bridge.textInput(false);if(this.modal!=undefined&&this.modal.kind!="list")this.acceptDialog();}else if(nav==gfx.ui.NavigationCode.TAB||nav==gfx.ui.NavigationCode.GAMEPAD_B||code==27){Selection.setFocus(null);this.bridge.textInput(false);if(this.platform!=0&&this.modal!=undefined&&this.modal.kind!="list")this.closeDialog();}return true;}
        if(code!=undefined){
            // A physical key can arrive both raw and translated. Own one route
            // until release, allowing holds without applying either route twice.
            var held=this.heldKeys[code];
            if(details.value=="keyDown"&&held!=undefined)return true;
            if(details.value=="keyHold"&&held!=undefined&&held!=details.code)return true;
            this.heldKeys[code]=details.code;
            if(this.raceMenuKey(details,code,control,details.value=="keyHold"))return true;
            if(this.keyDown(code,details.value=="keyHold"))return true;
        }else if(this.raceMenuKey(details,code,control,details.value=="keyHold"))return true;
        if(nav==gfx.ui.NavigationCode.UP)this.navigate(-1);
        else if(nav==gfx.ui.NavigationCode.DOWN)this.navigate(1);
        else if(nav==gfx.ui.NavigationCode.LEFT||nav==gfx.ui.NavigationCode.RIGHT) {
            // Holding speeds up: 1 step, then 3, then 10 per repeat (no coarse-step button).
            this.adjustRepeat=details.value=="keyHold"?(this.adjustRepeat||0)+1:0;
            var direction=(nav==gfx.ui.NavigationCode.LEFT?-1:1)*(this.adjustRepeat>12?10:this.adjustRepeat>4?3:1);
            this.adjustSlider(direction);
        }
        else if(nav==gfx.ui.NavigationCode.ENTER||nav==gfx.ui.NavigationCode.GAMEPAD_A)this.activate();
        else if(nav==gfx.ui.NavigationCode.TAB||nav==gfx.ui.NavigationCode.GAMEPAD_B||nav==gfx.ui.NavigationCode.ESCAPE)this.back();
        else if(nav==gfx.ui.NavigationCode.START)this.done();
        return true;
    }
    // The sliders have a single panel (the old debug / details panel is gone).
    // Sculpt panels: F6 (keyboard) or LB / RB (controller, no sculpt view). The right stick
    // click is not used.
    function cycleFocus(delta){if(this.modal!=undefined||this.mode!=3)return;this.sculpt.endGesture();var count=this.platform!=0?2:3;this.focusPanel=(this.focusPanel+(delta==-1?-1:1)+count)%count;this.refresh();}
    function activate()
    {
        if(this.modal!=undefined){this.acceptDialog();return;}
        if(this.mode==1){this.presetBrowser.activate();return;}
        if(this.leftList.active()){this.leftList.activate();return;}
        if(this.focusPanel==1){var panel=this.mode==3?this.ui.parts:this.ui.details;panel["row"+this.detailOffset].onRelease();return;}
        if(this.mode==0)this.selectSlider(this.activeSlider);
        else if(this.mode==3)this.sculpt.activate();
        else if(this.mode==1)this.presets.selectFile(this.presets.files[this.presets.selected]);
        else if(this.mode==2)this.ui.settings["row"+this.camera.selected].onRelease();
    }
    function keyDown(code,repeat)
    {
        if(this.textEntry.active)return this.textEntry.handleInput({value:repeat?"keyHold":"keyDown"},code);
        if(this.editingText()){if(code==13){Selection.setFocus(null);this.bridge.textInput(false);if(this.modal!=undefined&&this.modal.kind!="list")this.acceptDialog();}else if(code==27){Selection.setFocus(null);this.bridge.textInput(false);if(this.modal!=undefined)this.closeDialog();}return true;}
        if(this.modal!=undefined)return false;
        if(this.mode==1){
            if(code==33||code==34){if(this.presetBrowser.overPreview())this.presetBrowser.zoom(code==33?1:-1);else this.presetBrowser.scroll(code==33?5:-5);return true;}
            if(code==32){if(!this.presetBrowser.overPreview())this.presetSearch();return true;}
            if(code==69||code==67||code==73){if(!repeat){if(code==69)this.presetApply();else if(code==67)this.presetContext();else this.presetDetails();}return true;}
        }
        // Mode 0 pages with PgUp / PgDn; other modes keep zoom.
        if(this.mode!=0&&this.zoomKey(code))return true;
        if(code>=112&&code<=115){if(!repeat&&this.mode!=code-112)this.setMode(code-112);return true;}
        if(repeat&&code!=65&&code!=68)return code==81||code==117;
        if(code==65)this.adjustSlider(-1);
        else if(code==68)this.adjustSlider(1);
        else if(code==117)this.cycleFocus();
        else if(code==81&&this.mode==0)this.cycleCategory(-1);
        else if(code==90&&this.mode==3&&Key.isDown(17))this.sculpt.undo();
        else if(code==89&&this.mode==3&&Key.isDown(17))this.sculpt.redo();
        else return false;
        return true;
    }
    // The keys RaceMenu 0.5.0.0 users know (listed on the mod page).
    // Controls come from the game's control map.
    function raceMenuKey(details,code,control,repeat)
    {
        if(this.modal!=undefined||this.editingText())return false;
        var nav=details.navEquivalent;var N=gfx.ui.NavigationCode;
        if(this.mode==2){if(this.platform!=0&&control=="Jump"){if(!repeat)this.camera.reset();return true;}if(this.platform!=0&&control=="Wait"){this.camera.rate=Math.max(.5,this.camera.rate-.5);this.camera.render();return true;}return this.camera.handleKey(details,control);}
        if(this.mode==3){
            if(control=="Sprint"){this.sculpt.secondary(true);return true;}
            if(control=="Shout"||control=="Quicksave"||control=="Quickload"){
                if(!repeat){if(control=="Shout")this.sculpt.clearUnlocked();else if(control=="Quicksave")this.sculpt.exportHead();else this.sculpt.importHead();}
                return true;
            }
            if(this.focusPanel==0&&(nav==N.UP||nav==N.DOWN)){this.sculpt.cycleBrush(nav==N.UP?-1:1);return true;}
            return false;
        }
        if(this.mode==1){
            if(this.platform!=0&&control=="Sprint")control="Sneak"; // L3: list options in Presets
            var options=this.presetBrowser.view;
            if(options!=undefined&&options.settingsOpen()){
                var N1=gfx.ui.NavigationCode;
                if(nav==N1.UP||nav==N1.DOWN){options.settingsNavigate(nav==N1.UP?-1:1);return true;}
                if(control=="Activate"||nav==N1.ENTER||nav==N1.GAMEPAD_A||code==13){if(!repeat)options.settingsAction(options.settingsCursor);return true;}
                if(nav==N1.TAB||nav==N1.GAMEPAD_B||nav=="tab"||code==9||code==27||control=="Sneak"){if(!repeat)options.closeSettings();return true;}
                return true;
            }
            if(this.platform!=0&&(control=="Wait"||control=="Sneak"||control=="Jump")){
                if(!repeat){if(control=="Wait")this.presetSave();else if(control=="Sneak"){if(this.presetBrowser.onPresetInteractive()&&options!=undefined)options.openSettings();}else this.presetResetView();}
                return true;
            }
            if(control=="Quicksave"){if(!repeat)this.presetSave();return true;}
            if(control=="Quickload"){if(!repeat)this.presetApply();return true;}
            return false;
        }
        if(this.mode!=0)return false;
        if(control=="Jump"&&this.platform==0){if(!repeat)this.focusSearch();return true;}
        if(this.viewKey(details,control))return true;
        if(code==33||code==34){this.navigate((code==33?-1:1)*this.settingsPageSize());return true;}
        // In a colour / paint submenu Tab, Esc and B (the controller's B arrives as "tab")
        // go up one level.
        if(this.leftList.active()&&this.leftList.depth>0&&(code==9||code==27||nav==N.TAB||nav==N.ESCAPE||nav==N.GAMEPAD_B)){if(!repeat)this.leftList.back();return true;}
        if(code==9||nav==N.TAB)return true; // RaceMenu leaves Tab to the native menu
        if(this.leftList.active()){
            if(control=="Activate"){if(!repeat)this.leftList.activate();return true;}
            if(control==(this.platform==0?"Wait":"Jump")){if(!repeat)this.leftList.secondary();return true;}
            return false;
        }
        if(this.focusPanel!=0)return false;
        var s=this.activeSlider;var slider=s!=undefined&&s.step!=undefined&&!this.model.isChoice();
        if(control=="Activate"||nav==N.ENTER){if(!repeat)this.pressItem(s);return true;}
        // Keyboard keeps RaceMenu's arrows-change-category on rows without a slider. On a
        // controller left / right only ever adjusts sliders; categories are LB / RB.
        if((nav==N.LEFT||nav==N.RIGHT)&&!slider){if(this.platform==0)this.cycleCategory(nav==N.LEFT?-1:1);return true;}
        return false;
    }
    // RaceMenu.onItemPress: change race, else open the colour picker, else the parts panel.
    function pressItem(s)
    {
        if(s==undefined)return;
        if(this.model.isChoice()){this.selectSlider(s);return;}
        if(s.tint!=undefined){this.colors.openSlider(s);return;}
        if(s.browsable)this.browseParts(s);
    }
    // Previous / next mode: wraps, skipping Sculpt when sculpting is disabled.
    function switchMode(delta)
    {
        var count=this.bridge.chargen.bEnableSculpting==true?4:3;
        this.setMode((this.mode+delta+count)%count);
    }
    // Face / body zoom and face light, also while the colour picker or the part browser is open.
    // Gamepad: Light is Wait and the texture chooser is Jump (RaceMenu.setPlatform).
    // One press, one toggle: a controller button can arrive twice (no key code to de-duplicate).
    function viewKey(details,control)
    {
        if(details.value=="keyUp")return false;
        if(control=="Sprint"){if(details.value!="keyHold")this.camera.toggleZoom();return true;}
        if(control!=(this.platform==0?"Sneak":"Wait"))return false;
        if(details.value!="keyHold"&&!(getTimer()-this.lightPressed<150)){this.lightPressed=getTimer();this.camera.toggleLight();}
        return true;
    }
    function zoomKey(code)
    {
        if(code!=33&&code!=34)return false;
        this.camera.zoom(code==33?1:-1);return true;
    }
    function SetCategoriesList(){if(!this.model.setCategories(openracemenu.Bridge.array(arguments))){this.diagnostic(this.model.lastError);return;}this.refresh();this.publishReadiness();}
    // RSM_ExtendRace comes from RaceMenu's Papyrus and can be late or missing;
    // the plugin's own playable races fill the gaps, Papyrus forms still win.
    function addNativeRaces()
    {
        var api=this.bridge.api.plugins.OpenRaceMenuPreviews;if(api==undefined||typeof api.GetRaceForms!="function")return;
        var forms=api.GetRaceForms();if(forms==undefined)return;
        for(var i=0;i<forms.length;i++){var known=false;for(var j=0;j<this.model.raceForms.length;j++)if(this.model.raceForms[j].formId==forms[i].formId){this.model.raceForms[j].playable=true;known=true;}if(!known)this.model.raceForms.push(forms[i]);}
    }
    function SetRaceList(){this.addNativeRaces();if(!this.model.setRaces(openracemenu.Bridge.array(arguments))){this.diagnostic(this.model.lastError);return;}this.refresh();}
    function SetOptionSliders()
    {
        var addons=0;for(var a=0;a<this.model.sliders.length;a++)if(this.model.sliders[a].addon)addons++;
        if(!this.model.setNative(openracemenu.Bridge.array(arguments))){this.diagnostic(this.model.lastError);return;}
        this.trace("SetOptionSliders: "+this.model.sliders.length+" native sliders, generation "+this.model.generation+", "+addons+" addon sliders replaced");
        this.colors.clearTextureColors();
        // No pending edit or drag may target the previous backend generation.
        clearInterval(this.timer);this.timer=undefined;this.pending=undefined;
        clearInterval(this.dragTimer);this.dragTimer=undefined;this.dragSlider=undefined;
        if(this.modal.kind=="color"||this.modal.kind=="details"||(this.modal.scope==this&&this.modal.method=="acceptSlider"))this.closeDialog(true);
        this.presets.slidersReloaded();this.refresh();this.publishReadiness();
        if(this.ready&&!this.introDone){clearInterval(this.introTimer);this.introTimer=setInterval(this,"intro",50);}
    }
    function SetNameText(value){this.model.playerName=value;this.refresh();}
    function SetRaceText(value){this.model.raceName=value;this.refresh();}
    function ShowTextEntry(value)
    {
        // Vanilla contract: this is the platform choice (local text field vs.
        // virtual keyboard), NOT a request to display anything.
        this.nameEnabled=Boolean(value);this.nameConfigured=true;
    }
    function ShowTextEntryField()
    {
        // Only the native confirmation's OK callback authorizes name entry.
        // A repeated field callback must not overwrite edits or reopen a result.
        if(this.disposed||!this.nameConfigured||this.modal.kind=="name")return;
        this.nameConfigured=false;
        // The sculpt session is released before name entry.
        if(this.mode==3)this.setMode(0);else this.sculpt.leave();
        if(!this.nameEnabled){this.bridge.game("ShowVirtualKeyboard",[]);return;}
        this.inputDialog("Name",this.model.playerName,this,"nameEntered",undefined,26);this.modal.kind="name";
    }
    function nameEntered(value){this.model.playerName=value;this.bridge.game("ChangeName",[value]);this.refresh();}
    function HideLoadingIcon(){this.status("");if(this.pendingRace){this.pendingRace=false;this.bridge.event("RSM_RaceChanged","",0);}}
    // Closing: the panels slide out while the authored timeline (frames 2 - 9) fades out.
    function FadeOut(){
        var panels=[this.ui.navigation,this.ui.settings,this.ui.detailHost,this.ui.meshEditorHost];
        for(var i=0;i<panels.length;i++)if(panels[i]._visible){if(panels[i].ormHomeX==undefined){panels[i].ormHomeX=panels[i]._x;panels[i].ormHomeY=panels[i]._y;}openracemenu.Motion.play(panels[i],250,undefined,0,0,0,-24,0);}
        this.dispose();this.root.gotoAndPlay(2);
    }
    function moveCategoriesUp(){this.cycleCategory(1);}
    function RSM_AddSliders(){
        var args=openracemenu.Bridge.array(arguments);var before=this.model.sliders.length;var records=0;
        for(var i=0;i<args.length;i++)if(String(args[i])!="")records++;
        this.model.addSliders(args);
        this.trace("RSM_AddSliders: "+args.length+" args, "+records+" records, "+(this.model.sliders.length-before)+" accepted, generation "+this.model.generation+(records>0?", first '"+args[0]+"'":""));
        this.refresh();
    }
    function RSM_AddCategories(){var args=openracemenu.Bridge.array(arguments);this.model.addCategories(args);this.trace("RSM_AddCategories: "+args.length+" args, "+this.model.categories.length+" categories");this.refresh();}
    // Log only; never shown in the UI.
    function trace(message){if(typeof this.bridge.api.Log=="function")this.bridge.api.Log("OpenRaceMenu: "+message);}
    function RSM_SetSliderParameters(){var update=this.model.parameters(openracemenu.Bridge.array(arguments));if(this.model.lastError!=undefined)this.diagnostic(this.model.lastError);else if(update)this.refresh();}
    function RSM_SetSliderParametersEx(){var update=this.model.parametersEx(openracemenu.Bridge.array(arguments));if(this.model.lastError!=undefined)this.diagnostic(this.model.lastError);else if(update)this.refresh();}
    function RSM_AddWarpaints(){var args=openracemenu.Bridge.array(arguments);this.trace("RSM_AddWarpaints: "+args.length+" args, first '"+args[0]+"'");this.colors.addTextures(7,args);this.requestHair(args);}
    function RSM_AddBodyPaints(){this.colors.addTextures(256,openracemenu.Bridge.array(arguments));}
    function RSM_AddHandPaints(){this.colors.addTextures(257,openracemenu.Bridge.array(arguments));}
    function RSM_AddFeetPaints(){this.colors.addTextures(258,openracemenu.Bridge.array(arguments));}
    function RSM_AddFacePaints(){this.colors.addTextures(259,openracemenu.Bridge.array(arguments));}
    function RSM_AddTints(){this.colors.addTints("face",openracemenu.Bridge.array(arguments));}
    function RSM_AddBodyTints(){this.colors.addTints("body",openracemenu.Bridge.array(arguments));}
    function RSM_AddHandTints(){this.colors.addTints("hand",openracemenu.Bridge.array(arguments));}
    function RSM_AddFeetTints(){this.colors.addTints("feet",openracemenu.Bridge.array(arguments));}
    function RSM_AddFaceTints(){this.colors.addTints("overlayFace",openracemenu.Bridge.array(arguments));}
    function RSM_ToggleLoader(value){this.status(value?"Updating...":"");}
    function RSM_ExtendRace(form)
    {
        if(form==undefined||!openracemenu.Model.numeric(form.formId))return;
        if(typeof this.bridge.api.ExtendForm=="function")this.bridge.api.ExtendForm(Number(form.formId),form,true,true);
        var found=false;for(var i=0;i<this.model.raceForms.length;i++)if(this.model.raceForms[i].formId==form.formId){form.playable=this.model.raceForms[i].playable;this.model.raceForms[i]=form;found=true;break;}
        if(!found)this.model.raceForms.push(form);this.model.bindRaceForms();
    }
    function RSM_SetPresetSlot(slot)
    {
        if(!openracemenu.Model.numeric(slot)||Math.floor(Number(slot))!=Number(slot)){this.diagnostic("Preset slot: expected an integer");return;}
        // Opaque backend state: no invented slot range or file operation.
        this.model.presetSlot=Number(slot);this.presets.slot=Number(slot);
    }
    function clipboardError(message){this.RSM_ToggleLoader(false);this.diagnostic(message);}
    function RSM_SaveClipboard()
    {
        var values=openracemenu.Bridge.array(arguments);var parts=[];
        if(typeof this.bridge.api.SetClipboardData!="function"){this.clipboardError("System clipboard unavailable");return;}
        if(values.length==0||values.length>23){this.clipboardError("Clipboard: expected at most 23 face values");return;}
        for(var i=0;i<values.length;i++){
            if(!openracemenu.Model.numeric(values[i])||Math.abs(Number(values[i]))>2147483647){this.clipboardError("Clipboard: invalid face value");return;}
            // Cut the decimal representation, avoiding binary multiplication
            // turning an exact-looking 1.15 into 114.999... before truncation.
            var v=Number(values[i]);var decimal=String(v);var point=decimal.indexOf(".");
            if(decimal.toLowerCase().indexOf("e")>=0)parts.push("0"); // Within our bound, exponential notation is sub-cent.
            else {if(point>=0)decimal=decimal.substr(0,point+3);parts.push(String(Number(decimal)));}
        }
        this.bridge.api.SetClipboardData(parts.join(","));this.clipboard=values;this.status("Face values copied");this.refresh();
    }
    function RSM_LoadClipboard()
    {
        if(typeof this.bridge.api.GetClipboardData!="function"){this.clipboardError("System clipboard unavailable");return;}
        var text=this.bridge.api.GetClipboardData();
        if(typeof text!="string"||text.length==0||text.length>4096){this.clipboardError("Clipboard: no valid face values");return;}
        var fields=text.split(",");var values=[];
        if(fields.length>23){this.clipboardError("Clipboard: too many face values");return;}
        for(var i=0;i<fields.length;i++){
            var f=fields[i];var digit=false;
            for(var j=0;j<f.length;j++){var ch=f.charAt(j);if("0123456789".indexOf(ch)>=0)digit=true;if("0123456789+-.eE \t\r\n".indexOf(ch)<0){this.clipboardError("Clipboard: invalid number");return;}}
            if(!digit||!isFinite(Number(f))||Math.abs(Number(f))>2147483647){this.clipboardError("Clipboard: invalid number");return;}
            values.push(Number(f));
        }
        this.clipboard=values;
        for(var i=0;i<values.length;i++)this.bridge.event("RSM_ClipboardData",String(i),values[i]);
        this.bridge.event("RSM_ClipboardFinished","",0);
    }
    function dispose(){clearInterval(this.introTimer);this.introTimer=undefined;if(this.disposed)return;this.disposed=true;clearInterval(this.readinessTimer);this.readinessTimer=undefined;if(this.mode==1)this.presetBrowser.close();this.presets.application.cancel();this.presets.cancelSync();if(this.modal!=undefined)this.closeDialog();this.textEntry.close();this.endSliderDrag();this.flush();this.colors.clearTextureColors();this.sculpt.leave();this.camera.restore();this.apprentice.send();Mouse.removeListener(this.mouseListener);this.inputDelegate.removeEventListener("input",this,"onInput");this.heldKeys={};this.bridge.dispose();}
}
