class openrm.ColorPicker
{
    var root;var ui;var owner;var ready;var disposed;var color;var originalColor;var hue;var sat;
    var selected;var dirty;var invalid;var dragging;var mouseListener;var keyListener;var options;
    var names;var keys;var repeat;var fieldActive;var cursorScale;var stickX;var stickY;var stickTimer;var triggerTimer;var triggerTicks;var triggerDir;
    function ColorPicker(movie)
    {
        this.root=movie;this.ui=movie.view;this.color=0xFFFFFFFF;this.originalColor=this.color;
        this.hue=0;this.selected=0;this.dirty=false;this.ready=false;this.disposed=false;this.options={};
        this.names=["Red","Green","Blue","Opacity","Hue","Saturation","Brightness"];
        this.keys=["r","g","b","a","h","s","v"];
        this.root.owner=this;
        this.root.onEnterFrame=function(){this.owner.mount();};
    }
    function initialize(settings,host)
    {
        this.owner=host;this.options=settings;this.originalColor=settings.color;
        this.color=settings.color;this.track();this.dirty=false;
        if(this.ready)this.render();
    }
    function mount()
    {
        if(this.ui.hexInput==undefined)return;
        delete this.root.onEnterFrame;this.ready=true;
        for(var i=0;i<7;i++){
            var row=this.ui["row"+i];row.owner=this;row.index=i;
            row.label._width=openrm.Layout.sliderLabel(row);openrm.Layout.range(row);openrm.Layout.area(row.plainValue);
            row.value.type="input";row.value.selectable=true;row.value.maxChars=6;row.value.restrict="0-9.\\-";
            this.bindField(row.value,this.keys[i]);
            row.onRollOver=function(){if(!this.owner.editing())this.owner.select(this.index);};
            row.onPress=function(){
                this.owner.select(this.index);
                if(this._xmouse>=this.value._x){Selection.setFocus(this.value);Selection.setSelection(0,this.value.text.length);}
                else if(openrm.Layout.overTrack(this))this.owner.startDrag("row"+this.index);
            };
            row.onRelease=row.onReleaseOutside=function(){this.owner.endDrag();};row.useHandCursor=false;
        }
        this.ui.hexInput.restrict="0-9a-fA-F#";this.ui.hexInput.maxChars=9;this.bindField(this.ui.hexInput,"hex");
        this.ui.sv.owner=this;this.ui.sv.onPress=function(){this.owner.select(9);this.owner.startDrag("sv");};
        this.ui.sv.onRelease=this.ui.sv.onReleaseOutside=function(){this.owner.endDrag();};this.ui.sv.useHandCursor=false;
        this.ui.hue.owner=this;this.ui.hue.onPress=function(){this.owner.select(10);this.owner.startDrag("hue");};
        this.ui.hue.onRelease=this.ui.hue.onReleaseOutside=function(){this.owner.endDrag();};this.ui.hue.useHandCursor=false;
        this.button(this.ui.apply,"Apply","apply");this.button(this.ui.cancel,"Cancel","cancel");
        this.mouseListener={owner:this,onMouseMove:function(){this.owner.drag();},onMouseUp:function(){this.owner.endDrag();}};
        Mouse.addListener(this.mouseListener);
        // Standalone preview uses raw keys. An embedded host forwards translated
        // Scaleform input instead, so the same event is never handled twice.
        this.keyListener={owner:this,onKeyDown:function(){if(this.owner.owner==undefined)this.owner.handleInput({value:"keyDown"},Key.getCode());}};
        Key.addListener(this.keyListener);this.render();
    }
    function text(field,value){field.textAutoSize="shrink";// Skyrim translator lookup of "$<text>"; English stays when no entry exists.
        value=String(value);if(field.SetText==undefined&&value!=""&&value.charAt(0)!="$"&&value.indexOf("\n")<0&&isNaN(Number(value))){var key=value=="Name"||value=="Off"||value=="Options"||value=="Race"||value=="Weight"||value=="Ready Weapon"||value=="Shout"?"ORM_"+value:value;field.text="$"+key;if(field.text!="$"+key&&String(field.text).charAt(0)!="$")return;}if(field.SetText!=undefined)field.SetText(String(value));else field.text=String(value);}
    function button(clip,label,method)
    {
        this.text(clip.label,label);clip.owner=this;clip.method=method;
        var indicator=clip.selection.indicator;if(indicator!=undefined){indicator._width=clip.label.textWidth+25;indicator._x=clip.label._x+clip.label._width/2;}
        clip.onRollOver=function(){this.gotoAndStop("Selected");};clip.onRollOut=function(){this.gotoAndStop(this.owner.focusedButton()==this?"Selected":"Default");};
        clip.onRelease=function(){this.owner[this.method]();};clip.useHandCursor=false;
    }
    function bindField(field,key)
    {
        field.owner=this;field.channel=key;
        field.onSetFocus=function(){this.owner.textInput(true);};
        field.onKillFocus=function(){this.owner.textInput(false);};
        // Only the user's typing is validated: some setups also report the picker's
        // own text updates as changes, which must never leave a stale error behind.
        field.onChanged=function(){if(this.owner.editing()==this)this.owner.readField(this);};
    }
    function textInput(enabled){if(this.owner!=undefined)this.owner.onColorTextInput(enabled);}
    function editing()
    {
        var focus=Selection.getFocus();if(focus==String(this.ui.hexInput))return this.ui.hexInput;
        for(var i=0;i<7;i++)if(focus==String(this.ui["row"+i].value))return this.ui["row"+i].value;
        return undefined;
    }
    // 0-6 = channel rows, 7 = Apply, 8 = Cancel, 9 = colour field, 10 = hue strip.
    function select(index){if(index!=9&&this.fieldActive)this.activateField(false);this.selected=index;for(var i=0;i<7;i++)this.ui["row"+i].gotoAndStop(i==index?"Selected":"Default");
        this.ui.svSelection._visible=index==9;this.ui.hueSelection._visible=index==10;this.ui.hexSelection._visible=index==11;if(index!=this.selected)this.stopTrigger();if(this.ready)this.hint();
        this.ui.apply.gotoAndStop(index==7?"Selected":"Default");this.ui.cancel.gotoAndStop(index==8?"Selected":"Default");}
    // Status line: what left / right (and LT / RT) change for the current selection.
    function hint()
    {
        if(this.invalid)return;
        var field=this.selected==9;var pad=this.options.gamepad;
        if(this.selected==11){this.text(this.ui.status,pad?"A: enter a hex value":"Enter: type a hex value");return;}
        if(this.fieldActive){this.text(this.ui.status,pad?"Stick / D-pad: move   |   A / B: done":"Arrows / WASD: move   |   Enter / Tab: done");return;}
        this.text(this.ui.status,pad?(field?"A: move in the field   |   LT / RT: brightness":"Left / right: adjust   |   LT / RT: +/- 10"):
            (field?"Enter: move in the field   |   A / D Saturation":"A / D Adjust   |   Enter Apply   |   Tab Back"));
    }
    function focusedButton(){return this.selected==7?this.ui.apply:this.selected==8?this.ui.cancel:undefined;}
    function render()
    {
        if(!this.ready||this.disposed)return;
        openrm.Layout.capitals(this.ui.title);this.text(this.ui.title,this.options.title==undefined?"Color":this.options.title);openrm.Layout.applyCapitals(this.ui.title);
        var hsv=this.hsv();var values=[(this.color>>>16)&255,(this.color>>>8)&255,this.color&255,(this.color>>>24)&255,this.hue,Math.round(hsv.s*100),Math.round(hsv.v*100)];
        for(var i=0;i<7;i++){
            var row=this.ui["row"+i];this.text(row.label,i==3&&this.options.glow?"Glow strength":this.names[i]);
            if(this.editing()!=row.value)this.text(row.value,i==3&&this.options.glow?values[i]/10:Math.round(values[i]));
            openrm.Layout.setThumb(row,values[i]/this.maximum(i));
        }
        if(this.editing()!=this.ui.hexInput)this.text(this.ui.hexInput,this.hex(this.color));
        this.swatch(this.ui.original,this.originalColor);this.swatch(this.ui.preview,this.color);
        var tint=new Color(this.ui.sv.hueFill);tint.setRGB(this.rgb(this.hue,1,1));
        var field=openrm.Layout.home(this.ui.sv);var strip=openrm.Layout.home(this.ui.hue);
        this.ui.svCursor._x=field.x+field.w*hsv.s;this.ui.svCursor._y=field.y+field.h*(1-hsv.v);
        this.ui.hueCursor._x=strip.x+strip.w*this.hue/360;this.select(this.selected);
        this.hint();
    }
    function swatch(clip,value){var tint=new Color(clip.fill);tint.setRGB(value&0xFFFFFF);clip.fill._alpha=this.options.glow?100:((value>>>24)&255)*100/255;}
    function hex(value){var s="#";for(var i=7;i>=0;i--)s+="0123456789ABCDEF".charAt((value>>>(i*4))&15);return s;}
    function maximum(index){return index==4?360:index>4?100:255;}
    function hsv()
    {
        var r=((this.color>>>16)&255)/255;var g=((this.color>>>8)&255)/255;var b=(this.color&255)/255;
        var max=Math.max(r,Math.max(g,b));var min=Math.min(r,Math.min(g,b));var d=max-min;var h=this.hue==undefined?0:this.hue;
        if(d>0){if(max==r)h=60*((g-b)/d);else if(max==g)h=60*((b-r)/d+2);else h=60*((r-g)/d+4);}
        // Black has no hue or saturation of its own: keep the chosen ones, so the
        // pointer stays where it was dragged instead of jumping to the left edge.
        var sat=this.sat==undefined?0:this.sat;
        return {h:(h+360)%360,s:max==0?sat:d/max,v:max};
    }
    function track(){var c=this.hsv();this.hue=c.h;this.sat=c.s;}
    function rgb(h,s,v)
    {
        h=(h%360)/60;var c=v*s;var x=c*(1-Math.abs(h%2-1));var m=v-c;var a;
        if(h<1)a=[c,x,0];else if(h<2)a=[x,c,0];else if(h<3)a=[0,c,x];else if(h<4)a=[0,x,c];else if(h<5)a=[x,0,c];else a=[c,0,x];
        return (Math.round((a[0]+m)*255)<<16)|(Math.round((a[1]+m)*255)<<8)|Math.round((a[2]+m)*255);
    }
    function changed(){this.dirty=true;this.invalid=false;this.render();if(this.owner!=undefined)this.owner.onColorPreview(this.color,true);}
    function setColor(value,rebase)
    {
        if(this.dirty&&rebase)return;
        this.color=value;this.track();if(rebase)this.originalColor=value;this.render();
    }
    function setHSV(value,key)
    {
        var hsv=this.hsv();if(key=="h")this.hue=Math.max(0,Math.min(360,value));
        else {hsv[key]=Math.max(0,Math.min(1,value/100));if(key=="s")this.sat=hsv.s;}
        this.color=(this.color&0xFF000000)|this.rgb(this.hue,hsv.s,hsv.v);this.changed();
    }
    function setChannel(value,shift){value=Math.round(Math.max(0,Math.min(255,value)));this.color=(this.color&~(255<<shift))|(value<<shift);this.track();this.changed();}
    function setHex(value)
    {
        if(value.charAt(0)=="#")value=value.substr(1);
        var valid=value.length==8||value.length==6;for(var i=0;i<value.length;i++)if("0123456789abcdef".indexOf(value.charAt(i).toLowerCase())<0)valid=false;
        if(!valid){this.invalid=true;this.text(this.ui.status,"Use hex digits: RRGGBB or AARRGGBB");return false;}
        // RRGGBB keeps the current opacity.
        this.color=value.length==6?(this.color&0xFF000000)|parseInt(value,16):parseInt(value,16);this.track();this.changed();return true;
    }
    function readField(field)
    {
        if(field.channel=="hex")return this.setHex(field.text);
        var value=Number(field.text);if(field.text==""||!isFinite(value)){this.invalid=true;this.text(this.ui.status,"Enter a valid number");return false;}
        var index=0;for(var i=0;i<7;i++)if(this.keys[i]==field.channel)index=i;
        this.setValue(index,index==3&&this.options.glow?value*10:value);return true;
    }
    function setValue(index,value){if(index>3)this.setHSV(value,this.keys[index]);else this.setChannel(value,[16,8,0,24][index]);}
    // target: "sv", "hue" or "row0" ... Never the bare row number: in Skyrim's player
    // 0=="sv" is true, so dragging Red moved the colour field instead.
    function startDrag(target){Selection.setFocus(null);this.dragging=target;this.drag();}
    function drag()
    {
        if(this.disposed||this.dragging==undefined)return;
        if(this.dragging=="sv"){
            var field=openrm.Layout.home(this.ui.sv);var s=Math.max(0,Math.min(1,(this.ui._xmouse-field.x)/field.w));var v=1-Math.max(0,Math.min(1,(this.ui._ymouse-field.y)/field.h));
            this.sat=s;this.color=(this.color&0xFF000000)|this.rgb(this.hue,s,v);this.changed();
        }else if(this.dragging=="hue"){var strip=openrm.Layout.home(this.ui.hue);this.setHSV(Math.max(0,Math.min(360,(this.ui._xmouse-strip.x)/strip.w*360)),"h");}
        else {
            var row=this.ui[this.dragging];
            this.setValue(row.index,Math.round(openrm.Layout.dragged(row)*this.maximum(row.index)));
        }
    }
    function endDrag(){if(this.dragging!=undefined){this.drag();this.dragging=undefined;}}
    // The channel a selection edits: the colour field saturation (its brightness is LT / RT),
    // the hue strip the hue.
    function channel(index){return index==9?5:index==10?4:index;}
    function adjust(delta){if(this.selected==7||this.selected==8||this.selected==11)return;this.adjustChannel(this.channel(this.selected),delta);}
    function adjustChannel(index,delta)
    {
        var hsv=this.hsv();var values=[(this.color>>>16)&255,(this.color>>>8)&255,this.color&255,(this.color>>>24)&255,this.hue,Math.round(hsv.s*100),Math.round(hsv.v*100)];
        this.setValue(index,index==4?(values[4]+delta+360)%360:values[index]+delta);
    }
    function handleInput(details,code)
    {
        if(this.disposed)return true;
        var nav=details.navEquivalent;var once=details.value!="keyHold";
        var pad=details.ormPad;if(pad==undefined&&String(nav).substr(0,8)=="gamepad_")pad=String(nav).substr(8);
        var trigger=pad=="L2"||pad=="R2";
        if(details.value=="keyUp"){if(trigger)this.stopTrigger();return true;}
        var back=code==27||code==9||nav=="gamepad_B"||nav=="tab"||nav=="escape-gamepad_B";
        var accept=code==13||nav=="gamepad_A"||nav=="enter"||nav=="enter-gamepad_A"||details.ormControl=="Activate";
        // Colour field active (A on the field): stick / D-pad move its cursor in both
        // directions (left / right saturation, up / down brightness); A or B leave it.
        if(this.fieldActive){
            if(back||accept){if(once)this.activateField(false);return true;}
            if(trigger){if(once)this.startTrigger(pad=="R2"?1:-1);return true;}
            // The analog stick moves the cursor itself (diagonally too); the directions the
            // game derives from it would move it twice. The D-pad still steps.
            if(this.stickTimer!=undefined&&details.ormDpad!=true)return true;
            var dx=code==65||code==37||nav=="left"?-1:code==68||code==39||nav=="right"?1:0;
            var dy=code==87||code==38||nav=="up"?1:code==83||code==40||nav=="down"?-1:0;
            if(dx!=0||dy!=0){var amount=this.step(once);if(dx!=0)this.adjustChannel(5,dx*amount);if(dy!=0)this.adjustChannel(6,dy*amount);}
            return true;
        }
        if(back){if(once)this.cancel();return true;}
        var field=this.editing();
        if(field!=undefined){if(once&&(code==13||nav=="gamepad_A")&&this.readField(field)){Selection.setFocus(null);this.textInput(false);this.render();}return true;}
        var onButton=this.selected==7||this.selected==8;var onValue=!onButton&&this.selected!=11;
        // Top to bottom: colour field (9), hue strip (10), rows 0-6, Hex ARGB (11), Apply / Cancel.
        // Left / right switch Apply and Cancel; up from the field and down from the buttons wrap.
        var sel=this.selected;
        if(code==38||nav=="up")this.select(onButton?11:sel==11?6:sel==9?7:sel==10?9:sel==0?10:sel-1);
        else if(code==40||nav=="down")this.select(onButton?9:sel==9?10:sel==10?0:sel==6?11:sel==11?7:sel+1);
        else if(onButton&&(code==65||code==37||code==68||code==39||nav=="left"||nav=="right"))this.select(sel==7?8:7);
        else if(code==65||code==37||nav=="left")this.adjust(-this.step(once));
        else if(code==68||code==39||nav=="right")this.adjust(this.step(once));
        else if(once&&(code==13||nav=="gamepad_A"||details.ormControl=="Activate")){
            if(sel==9)this.activateField(true);else if(sel==11)this.enterHex();else if(sel==8)this.cancel();else this.apply();
        }
        // Controller: L1/R1 = channel min/max, L2/R2 = +/-10,
        // Quicksave stores the colour, Quickload restores it. On the colour field left / right
        // move saturation and LT / RT brightness; on the hue strip they move the hue.
        else if((pad=="L1"||pad=="R1")&&onValue){if(once){var edge=this.channel(sel);this.setValue(edge,pad=="R1"?this.maximum(edge):0);}}
        else if(trigger&&onValue){if(once)this.startTrigger(pad=="R2"?1:-1);}
        else if(once&&details.ormControl=="Quicksave"){if(this.owner!=undefined)this.owner.onColorSave(this.color);}
        else if(once&&details.ormControl=="Quickload"){var saved=this.owner!=undefined?this.owner.onColorLoad():undefined;if(saved!=undefined){this.color=saved;this.track();this.changed();}}
        return true;
    }
    // LT / RT: one step on press, then repeating while held (the game sends no repeats for
    // the triggers). Field: brightness (speeds up); elsewhere: +/- 10.
    function startTrigger(dir){this.stopTrigger();this.triggerDir=dir;this.triggerTicks=0;this.triggerStep(true);this.triggerTimer=setInterval(this,"triggerTick",60);}
    function triggerTick(){if(this.disposed){this.stopTrigger();return;}if(++this.triggerTicks>5)this.triggerStep(false);}
    function triggerStep(first){if(this.selected==9)this.adjustChannel(6,this.triggerDir*this.step(first));else this.adjust(this.triggerDir*10);}
    function stopTrigger(){clearInterval(this.triggerTimer);this.triggerTimer=undefined;}
    // Controller left stick (native input hook) while the colour field is active: moves its
    // cursor continuously, in any direction. True: the stick belongs to the picker.
    function stick(x,y)
    {
        if(!this.ready||this.disposed||!this.fieldActive){this.stopStick();return false;}
        this.stickX=Math.abs(x)>.2?x:0;this.stickY=Math.abs(y)>.2?y:0;
        if(this.stickX==0&&this.stickY==0)this.stopStick();
        else if(this.stickTimer==undefined)this.stickTimer=setInterval(this,"stepStick",16);
        return true;
    }
    function stepStick()
    {
        if(this.disposed||!this.fieldActive){this.stopStick();return;}
        var c=this.hsv();var s=Math.max(0,Math.min(1,c.s+this.stickX*.012));var v=Math.max(0,Math.min(1,c.v+this.stickY*.012));
        this.sat=s;this.color=(this.color&0xFF000000)|this.rgb(this.hue,s,v);this.changed();
    }
    function stopStick(){clearInterval(this.stickTimer);this.stickTimer=undefined;this.stickX=this.stickY=0;}
    // Hex ARGB on the controller: Skyrim's text entry (the field itself cannot take typing).
    function enterHex()
    {
        if(this.options.gamepad&&this.owner!=undefined&&typeof this.owner.onColorHexEntry=="function")this.owner.onColorHexEntry(this.hex(this.color));
        else{Selection.setFocus(this.ui.hexInput);Selection.setSelection(0,this.ui.hexInput.text.length);}
    }
    // The active field's cursor is shown larger.
    function activateField(on)
    {
        if(this.cursorScale==undefined)this.cursorScale=this.ui.svCursor._xscale;
        this.fieldActive=on;this.repeat=0;if(!on)this.stopStick();this.ui.svCursor._xscale=this.ui.svCursor._yscale=on?this.cursorScale*1.6:this.cursorScale;this.hint();
    }
    // Hold acceleration: 1 step, 3 after 5 repeats, 10 after 13.
    function step(once){this.repeat=once?0:(this.repeat||0)+1;return this.repeat>12?10:this.repeat>4?3:1;}
    function apply()
    {
        var field=this.editing();
        if(field!=undefined&&!this.readField(field))return;
        // An error only counts for the field being edited; the colour itself is always valid.
        if(field==undefined)this.invalid=false;
        if(this.invalid)return;
        this.endDrag();if(this.owner!=undefined)this.owner.onColorApply(this.color);
    }
    function trace(message){if(this.owner!=undefined&&typeof this.owner.onColorTrace=="function")this.owner.onColorTrace(message);}
    function cancel(){this.dragging=undefined;if(this.owner!=undefined)this.owner.onColorCancel();}
    function dispose(){if(this.disposed)return;this.stopStick();this.stopTrigger();this.disposed=true;this.dragging=undefined;this.textInput(false);Mouse.removeListener(this.mouseListener);Key.removeListener(this.keyListener);delete this.root.onEnterFrame;this.owner=undefined;}
}
