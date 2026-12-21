class openracemenu.Bridge
{
    var root;
    var api;
    var chargen;
    var nioverride;
    var calls;
    var inputAllowed;
    var lastKeycode;
    var keyBindings;
    var compatibility;
    var mappedKeys;
    var gamepad;
    function Bridge(movie)
    {
        this.root = movie;
        this.calls = [];
        this.inputAllowed = false;
        this.keyBindings = {};
        this.compatibility = new openracemenu.compat.Skee(this);
        this.reconnect();
    }
    function reconnect()
    {
        this.api = this.root.skse;
        if (this.api == undefined) this.api = _global.skse;
        if (this.api == undefined) this.api = skse;
        this.chargen = this.api.plugins.CharGen;
        this.mappedKeys = undefined;
        this.nioverride = this.api.plugins.NiOverride;
    }
    function available(name)
    {
        return this.compatibility.available(name);
    }
    function nativeCall(name, args)
    {
        return this.compatibility.nativeCall(name,args);
    }
    function dye(name, args)
    {
        return this.compatibility.dye(name,args);
    }
    function partData(s)
    {
        return this.compatibility.partData(s);
    }
    function canBrowseParts(s,info)
    {
        return this.compatibility.canBrowseParts(s,info);
    }
    function game(name, args)
    {
        // GameDelegate mutates the parameter array. Never give it model storage.
        gfx.io.GameDelegate.call(name, args.slice());
    }
    function event(name, text, value)
    {
        if (this.api.SendModEvent != undefined) this.api.SendModEvent(name, text == undefined ? "" : String(text), value == undefined ? 0 : value);
    }
    function callback(name, scope, method)
    {
        gfx.io.GameDelegate.addCallBack(name, scope, method);
        this.calls.push(name);
    }
    function dispose()
    {
        this.textInput(false);
        for (var i=0; i<this.calls.length; i++) gfx.io.GameDelegate.removeCallBack(this.calls[i]);
        this.calls = [];
    }
    function textInput(enabled)
    {
        if(this.inputAllowed==enabled)return;
        this.inputAllowed=enabled;
        if(this.api.AllowTextInput!=undefined)this.api.AllowTextInput(enabled);
        else if(enabled)this.game("SetAllowTextInput",[]);
    }
    function keyCode(details)
    {
        // Skyrim can translate physical A/D/E into Left/Right/Accept before
        // Flash sees the event. SKSE supplies the original DirectInput code.
        this.lastKeycode=undefined;
        if(typeof this.api.GetLastKeycode=="function"){
            // A second held key can replace SKSE's last key. Keep the mapping
            // from the initial press for repeats and release of each Flash key.
            var scan=this.keyBindings[details.code];
            if(details.value=="keyDown"||scan==undefined)scan=Number(this.api.GetLastKeycode(details.value!="keyUp"));
            // The left stick navigates like the D-pad but is no button: SKSE's last key code is
            // then whatever was pressed before (LT / RT ...), never this input. Only the D-pad's
            // own codes (266 - 269) belong to a gamepad direction.
            var dir=details.navEquivalent;
            if((dir=="up"||dir=="down"||dir=="left"||dir=="right")&&scan>=256&&(scan<266||scan>269))scan=NaN;
            if(details.value=="keyUp")delete this.keyBindings[details.code];
            else this.keyBindings[details.code]=scan;
            if(isFinite(scan)&&scan>0&&scan<282&&scan!=255){
                this.lastKeycode=scan;
                if(scan>=256)return undefined;
                if(scan==29||scan==157)return 17;if(scan==33)return 70;
                if(scan==30)return 65;if(scan==32)return 68;
                if(scan==16)return 81;if(scan==18)return 69;
                if(scan==19)return 82;if(scan==57)return 32;
                if(scan==20)return 84;if(scan==50)return 77;
                if(scan==64)return 117;if(scan==56)return 18;
                if(scan==44)return 90;if(scan==21)return 89;
                if(scan==63)return 116;if(scan==67)return 120;
                if(scan>=59&&scan<=62)return 112+scan-59;
                if(scan==201)return 33;if(scan==209)return 34;
                if(scan==28)return 13;if(scan==15)return 9;if(scan==1)return 27;
            }
        }
        return details.code;
    }
    // RaceMenu binds game controls, not fixed keys (skyui GlobalFunctions.getMappedKey):
    // keyboard first, then mouse, gamepad on console platforms. Context 0 = Gameplay.
    function mappedKey(control)
    {
        // Controller: OpenRaceMenu's own fixed layout, never the game's control map (custom
        // control maps moved or doubled buttons). Keyboard / mouse keep the control map.
        if(this.gamepad)return openracemenu.Bridge.padKey(control);
        if(this.mappedKeys==undefined)this.mappedKeys={};
        if(this.mappedKeys[control]!=undefined)return this.mappedKeys[control];
        var key=-1;
        if(typeof this.api.GetMappedKey=="function"){
            if(this.gamepad)key=Number(this.api.GetMappedKey(control,2,0));
            else{key=Number(this.api.GetMappedKey(control,0,0));if(!(key>=0))key=Number(this.api.GetMappedKey(control,1,0));}
        }
        if(!(key>=0))key=-1;
        this.mappedKeys[control]=key;return key;
    }
    // The RaceMenu control name bound to this input, or undefined.
    // The button behind an input. A left-stick direction is no button: whatever code SKSE
    // still holds (the last button pressed: X, A, LT ...) does not belong to it.
    function scanCode(details)
    {
        var scan=details.skseKeycode!=undefined?Number(details.skseKeycode):this.lastKeycode;
        var dir=details.navEquivalent;
        if((dir=="up"||dir=="down"||dir=="left"||dir=="right")&&scan>=256&&(scan<266||scan>269))return undefined;
        return scan;
    }
    function control(details)
    {
        var scan=this.scanCode(details);
        if(scan==undefined||!(scan>0))return undefined;
        // LB / RB / LT / RT are fixed (category / preset context / mesh zoom, mode): a game
        // action bound there never fires in the menu.
        if(openracemenu.Bridge.fixedCode(scan))return undefined;
        var names=["Activate","Ready Weapon","Sprint","Sneak","Jump","Wait","Shout","Toggle POV","Quicksave","Quickload"];
        for(var i=0;i<names.length;i++)if(this.mappedKey(names[i])==scan)return names[i];
        // Custom control maps may leave Quicksave/Quickload unbound: F5 / F9 then.
        if(scan==63&&this.mappedKey("Quicksave")<0)return "Quicksave";
        if(scan==67&&this.mappedKey("Quickload")<0)return "Quickload";
        return undefined;
    }
    // The controller layout (SKSE gamepad codes): A Activate / Accept, B Cancel, L3 Done (the
    // game itself opens Done on L3), X Sprint (zoom, secondary; Sneak in Presets), Y Jump,
    // Back Wait, D-pad directions. The right stick click (R3, Toggle POV) is not used.
    // LB / RB / LT / RT are fixed elsewhere (fixedPad); Shout and Quicksave / Quickload
    // have no button.
    static function padKey(control)
    {
        if(control=="Activate"||control=="Accept")return 276;if(control=="Cancel")return 277;
        if(control=="Ready Weapon")return 272;if(control=="Jump")return 279;if(control=="Wait")return 271;
        if(control=="Sprint"||control=="Sneak")return 278;
        if(control=="Up")return 266;if(control=="Down")return 267;if(control=="Left")return 268;if(control=="Right")return 269;
        return -1;
    }
    // SKSE gamepad key codes (kGamepadOffset 266).
    static var PAD_BACK=271;static var PAD_L3=272;static var PAD_LB=274;static var PAD_RB=275;static var PAD_LT=280;static var PAD_RT=281;
    static function fixedCode(code){return code==274||code==275||code==280||code==281;}
    // "L1" / "R1" / "L2" / "R2" for the fixed shoulder buttons and triggers, else undefined.
    function fixedPad(details)
    {
        var nav=details.navEquivalent;var N=gfx.ui.NavigationCode;
        if(nav==N.GAMEPAD_L1)return "L1";if(nav==N.GAMEPAD_R1)return "R1";
        if(nav==N.GAMEPAD_L2)return "L2";if(nav==N.GAMEPAD_R2)return "R2";
        var scan=this.scanCode(details);
        if(scan==274)return "L1";if(scan==275)return "R1";if(scan==280)return "L2";if(scan==281)return "R2";
        return undefined;
    }
    // Controls for a bottom-bar hint: the game's binding, or L3 where Sprint was displaced.
    function hintControl(name)
    {
        if(this.gamepad)return {keyCode:openracemenu.Bridge.padKey(name)};
        return {name:name,context:0};
    }
    // A game control without a button on the controller (Shout, Quicksave ...).
    function displaced(name){if(!this.gamepad)return false;var key=this.mappedKey(name);return key<0||openracemenu.Bridge.fixedCode(key);}
    static function bind(scope, method)
    {
        return function() { return scope[method].apply(scope, arguments); };
    }
    static function array(args)
    {
        if (args.length == 1 && args[0] instanceof Array) return args[0];
        return Array.prototype.slice.call(args);
    }
    static function finite(value, fallback)
    {
        var n = Number(value);
        return isNaN(n) || !isFinite(n) ? fallback : n;
    }
}
