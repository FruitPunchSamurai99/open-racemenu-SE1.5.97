// Stable UI contract over RaceMenu 0.5.0.0's CharGen/NiOverride Scaleform API.
// The backend (even an empty catalog) always remains authoritative.
class openracemenu.compat.Skee
{
    var bridge;
    function Skee(bridge) { this.bridge=bridge; }
    function available(name) { return typeof this.bridge.chargen[name]=="function"; }
    function nativeCall(name,args) {
        var api=this.bridge.chargen;
        if(typeof api[name]!="function")return undefined;
        return api[name].apply(api,args);
    }
    function dye(name,args) {
        var api=this.bridge.nioverride;
        if(typeof api[name]!="function")return undefined;
        return api[name].apply(api,args);
    }
    // RaceMenu 0.5.0.0 owns the part catalog and tags.
    function partData(s) {
        return this.nativeCall("GetSliderPartData",[s.id]);
    }
    function canBrowseParts(s,info) {
        return !s.addon&&s.step!=undefined&&this.available("GetSliderPartData")&&info.parts>0;
    }
}
