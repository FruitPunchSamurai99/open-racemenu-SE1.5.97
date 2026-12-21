// Use the game's normal RaceSexMenu controls and wait for their slider reloads.
// SKEE preset loading runs after both changes, which reset native appearance.
class openracemenu.PresetApply
{
    var menu;var pending;var timer;
    function PresetApply(owner){this.menu=owner;}
    function playerContext(){var plugin=this.menu.bridge.api.plugins.OpenRaceMenuPreviews;return typeof plugin.GetPlayerContext=="function"?plugin.GetPlayerContext():undefined;}
    function raceEntry(id){for(var i=0;i<this.menu.model.races.length;i++)if(this.menu.model.races[i].formId==id)return this.menu.model.races[i];}
    function sexSlider(){for(var i=0;i<this.menu.model.sliders.length;i++){var s=this.menu.model.sliders[i];if(!s.addon&&s.callback=="ChangeSex")return s;}}
    function begin(request)
    {
        if(this.pending!=undefined||this.menu.presets.sync!=undefined||this.menu.pendingRace){this.menu.status("Wait for the current appearance change to finish");return;}
        var current=this.playerContext();var target=request.context;
        if(current==undefined||target==undefined||!openracemenu.Model.numeric(target.race)||(target.sex!=0&&target.sex!=1)){this.menu.status("Preset race / sex unavailable");return;}
        if(current.race!=target.race&&this.raceEntry(target.race)==undefined){this.menu.status("Preset race is not available in the game's race list");return;}
        if(current.sex!=target.sex&&this.sexSlider()==undefined){this.menu.status("Game sex control unavailable");return;}
        var data={};if(this.menu.bridge.nativeCall("ReadPreset",[request.file.path,data,this.menu.presets.isJson(request.file.path)])!==false){this.menu.status("Preset could not be read");return;}
        this.menu.endSliderDrag();this.menu.flush();
        this.pending={file:request.file,context:target,phase:"ready",deadline:getTimer()+20000};
        this.menu.modal={kind:"applying"};this.menu.ui.dialog._visible=false;
        this.menu.status("Applying "+request.file.name+" ("+target.label+")...");
        this.timer=setInterval(this,"tick",16);this.tick();
    }
    function tick()
    {
        var p=this.pending;if(p==undefined)return;
        if(this.menu.disposed){this.cancel();return;}
        if(getTimer()>p.deadline){this.fail("Race / sex change did not finish; preset was not loaded");return;}
        var current=this.playerContext();if(current==undefined){this.fail("Player appearance unavailable");return;}
        if(p.phase=="race"||p.phase=="sex"){
            if(this.menu.model.generation<=p.generation)return;
            if(p.phase=="race"&&(this.menu.pendingRace||current.race!=p.context.race))return;
            if(p.phase=="sex"&&current.sex!=p.context.sex)return;
            p.phase="ready";
        }
        if(current.race!=p.context.race){
            var race=this.raceEntry(p.context.race);if(race==undefined){this.fail("Preset race unavailable");return;}
            p.phase="race";p.generation=this.menu.model.generation;this.menu.pendingRace=true;
            this.menu.colors.clearTextureColors();this.menu.bridge.game("ChangeRace",[race.index,-1]);return;
        }
        // Synchronize the list highlight even when the game does not resend it.
        for(var i=0;i<this.menu.model.races.length;i++)this.menu.model.races[i].active=this.menu.model.races[i].formId==current.race;
        if(current.sex!=p.context.sex){
            var s=this.sexSlider();if(s==undefined){this.fail("Game sex control unavailable");return;}
            p.phase="sex";p.generation=this.menu.model.generation;
            this.menu.bridge.game(s.callback,[p.context.sex,s.id]);this.menu.bridge.event("RSM_SliderChange",s.callback,p.context.sex);return;
        }
        var file=p.file;this.cancel();this.menu.presets.loadFile(file);
    }
    function fail(message){this.cancel();this.menu.status(message);}
    function cancel(){clearInterval(this.timer);this.timer=undefined;this.pending=undefined;if(this.menu.modal.kind=="applying"){this.menu.modal=undefined;this.menu.bottomHints();}}
}
