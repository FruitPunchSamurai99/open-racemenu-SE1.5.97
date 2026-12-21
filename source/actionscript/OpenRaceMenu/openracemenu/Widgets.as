class openracemenu.Widgets
{
    static var translator;static var translations;
    // Opacity of disabled rows, sampled from the authored disabledLook.
    static var disabledAlpha=35;static var diamondSwatches=false;
    // Localisation through Skyrim's own Scaleform translator, as RaceMenu and
    // SkyUI do: "$<English text>" is looked up in interface/translations/*_<lang>.txt
    // (SKSE loads every such file). Without an entry the English text is kept.
    // The lookup uses an authored text field (the target, or the registered
    // status field) within the same frame; no display object is created.
    // Skyrim matches translation keys case-insensitively and its own file wins: these words
    // would come out as "OPTIONS", "NAME", "Ready/Sheathe" ... so OpenRaceMenu uses $ORM_ keys.
    static function key(value){return value=="Name"||value=="Off"||value=="Options"||value=="Race"||value=="Weight"||value=="Ready Weapon"||value=="Shout"?"ORM_"+value:value;}
    static function tr(value,probe)
    {
        if(typeof value!="string"||value==""||value.charAt(0)=="$"||!isNaN(Number(value))||value.indexOf("\n")>=0||value.indexOf("\r")>=0)return value;
        if(openracemenu.Widgets.translations==undefined)openracemenu.Widgets.translations={};
        var cached=openracemenu.Widgets.translations[value];if(cached!=undefined)return cached;
        var field=probe!=undefined?probe:openracemenu.Widgets.translator;if(field==undefined)return value;
        var previous=field.text;field.text="$"+openracemenu.Widgets.key(value);var out=field.text;
        if(probe==undefined)field.text=previous;
        // No entry: the field echoes the key (a single-line field may also alter it), so anything still starting with "$" is untranslated.
        var result=out==undefined||out==""||out.charAt(0)=="$"?value:out;
        openracemenu.Widgets.translations[value]=result;return result;
    }
    static function text(field,value)
    {
        field.textAutoSize="shrink";
        var shown=openracemenu.Widgets.tr(String(value),field.SetText==undefined?field:undefined);
        if(field.SetText!=undefined) field.SetText(shown);
        else field.text=shown;
    }
    // Panel titles: capitals when the authored text is in capitals.
    static function title(field,value)
    {
        openrm.Layout.capitals(field);openracemenu.Widgets.text(field,value);openrm.Layout.applyCapitals(field);
    }
    static function categoryTitle(field,value)
    {
        openrm.Layout.capitals(field);openracemenu.Widgets.categoryText(field,value);openrm.Layout.applyCapitals(field);
    }
    static function categoryText(field,value)
    {
        // Translate first, then change only the displayed label. Backend names,
        // category keys and tags remain opaque and retain their original case.
        openracemenu.Widgets.text(field,value);
        var label=field.text.toLowerCase();var result="";var initial=true;
        for(var i=0;i<label.length;i++){
            var c=label.charAt(i);result+=initial?c.toUpperCase():c;
            initial=c==" "||c=="\t"||c=="\n"||c=="-"||c=="/"||c=="_";
        }
        field.text=result;
    }
    static function row(clip,label,value,selected,disabled,scope,method,data)
    {
        clip._visible=true;
        clip.gotoAndStop(disabled?"Disabled":selected?"Selected":"Default");
        clip._alpha=disabled?openracemenu.Widgets.disabledAlpha:100;
        // Column layout first: the label's width decides text fitting, the selection
        // indicator and the equip marker (rows are reused between slider and race lists).
        // Authored: the value beside the slider and the full-width label; plainValue is the
        // value's place in rows without a slider.
        if(clip.track!=undefined){
            var name=openrm.Layout.home(clip.label);var slider=data.step!=undefined;
            var place=openrm.Layout.home(clip.value);var plain=openrm.Layout.area(clip.plainValue);if(!slider)place=plain;
            clip.label._width=slider?openrm.Layout.sliderLabel(clip):name.w;
            clip.value._x=place.x;clip.value._width=place.w;
            if(slider)openrm.Layout.setThumb(clip,Math.max(0,Math.min(1,(data.value-data.min)/Math.max(.000001,data.max-data.min))));
            else openrm.Layout.range(clip);
        }
        openracemenu.Widgets.text(clip.label,label);
        openracemenu.Widgets.text(clip.value,value==undefined?"":value);
        openracemenu.Widgets.fitSelection(clip);
        clip.owner=scope;clip.handler=method;clip.data=data;clip.disabled=disabled;clip.chosen=selected;
        clip.track._visible=data.step!=undefined;clip.thumb._visible=data.step!=undefined;
        clip.swatch._visible=data.tint!=undefined;
        clip.detailButton._visible=data.browsable==true&&data.tint==undefined;
        // Hair colour has no opacity (RaceMenu sends 0 until it knows the colour): always opaque.
        openracemenu.Widgets.turnSwatch(clip.swatch);
        if(data.tint!=undefined)openracemenu.Widgets.swatch(clip.swatch,data.tint.type==128?(data.tint.color|0xFF000000):data.tint.color);
        clip.textureIcon._visible=data.textureAction!=undefined;
        // Alone in its row the texture button takes the colour swatch's column.
        if(clip.textureIcon!=undefined){
            var home=openrm.Layout.home(clip.textureIcon);var alone=openrm.Layout.area(clip.textureAlone);
            clip.textureIcon._x=clip.textureIcon._visible&&!clip.swatch._visible&&!clip.detailButton._visible?alone.x:home.x;
        }
        // SkyUI's inventory equip marker (the current race).
        clip.equipIcon._visible=data.equipped==true;
        clip.onRollOver=function(){
            if(!openracemenu.Widgets.interactive(this)||this.disabled)return;
            this.gotoAndStop("Selected");
            if(this.handler=="selectSlider"){if(this.owner.dragSlider==undefined)this.owner.focusSlider(this.data);}
            else if(this.owner.hoverRow!=undefined&&this.owner.hoverRow(this,Number(this._name.substr(3))))openracemenu.Widgets.moveSelection(this);
        };
        clip.onRollOut=function(){this.gotoAndStop(this.disabled?"Disabled":this.chosen?"Selected":"Default");this.swatch.gotoAndStop("Default");this.textureIcon.gotoAndStop("Default");};
        clip.onMouseMove=function(){
            if(this.swatch._visible)this.swatch.gotoAndStop(openracemenu.Widgets.overSwatch(this)?"Hover":"Default");
            if(this.textureIcon._visible)this.textureIcon.gotoAndStop(openracemenu.Widgets.overTexture(this)?"Hover":"Default");
        };
        clip.onPress=function(){
            this.dragged=false;this.colorPressed=false;this.detailPressed=false;this.texturePressed=false;
            if(!openracemenu.Widgets.interactive(this)||this.disabled)return;
            if(this.handler=="selectSlider")this.owner.focusSlider(this.data);
            if((this.handler=="selectSlider"||this.data.colorAction!=undefined)&&openracemenu.Widgets.overSwatch(this)){this.colorPressed=true;return;}
            if(openracemenu.Widgets.overTexture(this)){this.texturePressed=true;return;}
            if(this.handler=="selectSlider"&&openracemenu.Widgets.overDetail(this)){this.detailPressed=true;return;}
            if(this.data.step!=undefined&&this.handler=="selectSlider"&&openrm.Layout.overTrack(this)){
                this.dragged=true;this.owner.startSliderDrag(this,this.data);
            }
        };
        clip.onRelease=function(){
            if(!openracemenu.Widgets.interactive(this))return;
            if(this.texturePressed){this.texturePressed=false;if(openracemenu.Widgets.overTexture(this))this.data.controlScope[this.data.textureAction](this.data);}
            else if(this.detailPressed){this.detailPressed=false;if(openracemenu.Widgets.overDetail(this))this.owner.browseParts(this.data);}
            else if(this.colorPressed){this.colorPressed=false;if(openracemenu.Widgets.overSwatch(this)){
                if(this.data.colorAction!=undefined)this.data.controlScope[this.data.colorAction](this.data);
                else this.owner.colors.openSlider(this.data);
            }}else if(this.dragged){this.dragged=false;this.owner.endSliderDrag();}else if(!this.disabled)this.owner[this.handler](this.data);
        };
        clip.onReleaseOutside=function(){this.colorPressed=this.texturePressed=this.detailPressed=false;if(this.dragged){this.dragged=false;this.owner.endSliderDrag();}};
        clip.useHandCursor=false;
    }
    // The highlight follows the mouse: the row under it takes the selection from the one that
    // had it. Pinned rows (the active brush) stay marked.
    static function moveSelection(clip)
    {
        var panel=clip._parent;
        for(var i=0;panel["row"+i]!=undefined;i++){
            var other=panel["row"+i];if(other==clip||!other.chosen||other.pinned)continue;
            other.chosen=false;other.gotoAndStop(other.disabled?"Disabled":"Default");
        }
        clip.chosen=true;
    }
    // openrm.ini [Text]: a label in capitals.
    static function upper(clip)
    {
        clip.label.text=clip.label.text.toUpperCase();openracemenu.Widgets.fitSelection(clip);
    }
    // Linear 0.5 s tween of the tab art and label, like RaceMenu's TweenLite call.
    // Only the slot's child and the label move; the timeline keeps the slot alpha.
    // How far is authored: frames "up" and "over" of the slot.
    static function slide(clip,over)
    {
        var art=clip.slot.background;if(art==undefined)return;
        if(clip.slideBase==undefined){
            var pose=openrm.Layout.poses(clip.slot,["up","over"],["background"]);
            clip.slideBase={art:pose.up.background.y,label:clip.label._y,offset:0,distance:pose.over.background.y-pose.up.background.y};
        }
        var target=over?clip.slideBase.distance:0;
        var from=clip.slideBase.offset;if(from==target){delete clip.onEnterFrame;return;}
        var start=getTimer();
        clip.onEnterFrame=function(){
            var b=this.slideBase;var t=Math.min(1,(getTimer()-start)/500);b.offset=from+(target-from)*t;
            this.slot.background._y=b.art+b.offset;this.label._y=b.label+b.offset;
            if(t>=1)delete this.onEnterFrame;
        };
    }
    // Vanilla MessageBoxButton: the selection brackets span the text plus 25 px.
    static function fitSelection(clip)
    {
        var indicator=clip.selection.indicator;if(indicator==undefined)return;
        indicator._width=clip.label.textWidth+25;indicator._x=clip.label._x+clip.label._width/2;
    }
    // openrm.ini [Colors] bDiamondSwatches: the colour box turned by 45 degrees around its middle.
    static function turnSwatch(clip)
    {
        if(!openracemenu.Widgets.diamondSwatches||clip._rotation!=0)return;
        var b=clip.getBounds(clip);var before={x:(b.xMin+b.xMax)/2,y:(b.yMin+b.yMax)/2};var after={x:before.x,y:before.y};
        clip.localToGlobal(before);clip._rotation=45;clip.localToGlobal(after);
        clip._parent.globalToLocal(before);clip._parent.globalToLocal(after);
        clip._x+=before.x-after.x;clip._y+=before.y-after.y;
    }
    static function overSwatch(clip){return clip.swatch._visible&&openrm.Layout.over(clip,clip.swatch,0);}
    static function overDetail(clip){return clip.detailButton._visible&&openrm.Layout.over(clip,clip.detailButton,4);}
    static function overTexture(clip){return clip.textureIcon._visible&&openrm.Layout.over(clip,clip.textureIcon,4);}
    static function swatch(clip,color)
    {
        var fill=new Color(clip.fill);fill.setRGB(color&0xFFFFFF);
        clip.fill._alpha=((color>>>24)&255)*100/255;
    }
    static function interactive(clip)
    {
        var menu=clip.owner.ui!=undefined?clip.owner:clip.owner.menu;
        return menu.modal==undefined||clip._parent==menu.ui.dialog||(menu.modal.kind=="details"&&clip._parent==menu.ui.modeTabs);
    }
    static function hideRows(panel,count)
    {
        for(var i=0;i<count;i++) panel["row"+i]._visible=false;
    }
    static function list(panel,items,offset,count,selected,scope,method)
    {
        openracemenu.Widgets.hideRows(panel,count);
        for(var i=0;i<count&&i+offset<items.length;i++) {
            var d=items[i+offset];
            openracemenu.Widgets.row(panel["row"+i],d.name,d.display,i+offset==selected,d.disabled,scope,method,d);
        }
        openracemenu.Widgets.text(panel.position,items.length==0?"No entries":(offset+1)+" - "+Math.min(items.length,offset+count)+" / "+items.length);
        // SkyUI scrollbar beside the rows, as long as authored for all rows; the panel
        // handles onScrollTo.
        if(panel.scrollbar!=undefined)openrm.ScrollBar.update(panel.scrollbar,offset,count,items.length,openrm.ScrollBar.authored(panel.scrollbar)-(openrm.Layout.rows(panel)-count)*openrm.Layout.step(panel));
    }
    static function number(n)
    {
        return String(Math.round(n*1000)/1000);
    }
    static function plain(value)
    {
        var result="";var tag=false;
        for(var i=0;i<value.length;i++){var c=value.charAt(i);if(c=="<")tag=true;else if(c==">")tag=false;else if(!tag)result+=c;}
        return result;
    }
}
