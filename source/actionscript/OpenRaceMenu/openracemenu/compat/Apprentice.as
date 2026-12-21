// Apprentice - A Class Overhaul: its class and trait choices as list categories.
// Apprentice's own plugin supplies the data (_global.LAM: the JSON lists and the tracker
// globals of the previous choice) and calls RaceSexPanelsInstance.InitData whenever the
// menu opens. The choices go back as Apprentice's mod events when the menu closes.
class openracemenu.compat.Apprentice
{
    static var KINDS=[
        {kind:"class",file:"Data/SKSE/Plugins/app_classes.json",tracker:"CLASS",header:"$APPCLASSHEADER",fallback:"Class",event:"ClassMenu_Callback",option:"useClass"},
        {kind:"trait",file:"Data/SKSE/Plugins/app_traits.json",tracker:"TRAIT",header:"$APPTRAITHEADER",fallback:"Trait",event:"TraitMenu_Callback",option:"useTrait"}];
    var menu;var lists;
    function Apprentice(owner){this.menu=owner;this.lists={};}
    static function key(kind){return "apprentice:"+kind;}
    function init()
    {
        var lam=_global.LAM;if(typeof lam.GetJSONData!="function")return;
        // SKSE/Plugins/Apprentice.ini (bRaceMenuUseClass / bRaceMenuUseTrait), read by our plugin.
        var options=this.menu.bridge.api.plugins.OpenRaceMenuPreviews.Apprentice;
        var kinds=openracemenu.compat.Apprentice.KINDS;
        for(var k=0;k<kinds.length;k++){
            var kind=kinds[k];
            if(options!=undefined&&options[kind.option]==false)continue;
            var data=lam.GetJSONData(kind.file);if(data==undefined||!(data.length>0))continue;
            var items=[];
            for(var i=0;i<data.length;i++){
                var d=data[i];if(d==undefined||d.UniqueKey==undefined||String(d.UniqueKey)=="")continue;
                items.push({name:String(d.Name),description:d.Description==undefined?"":String(d.Description),key:String(d.UniqueKey),index:i,kind:kind.kind});
            }
            if(items.length==0)continue;
            // The tracker counts from 1 in the order of the JSON list (CLASS001 is the first entry); 0 is no choice yet.
            var tracker=typeof lam.GetTESGlobal=="function"?Number(lam.GetTESGlobal(kind.tracker)):NaN;
            var previous=this.lists[kind.kind];
            var list={kind:kind,items:items,tracked:isFinite(tracker),defaultKey:tracker>0&&data[tracker-1].UniqueKey!=undefined?String(data[tracker-1].UniqueKey):"",chosen:previous.chosen};
            this.lists[kind.kind]=list;this.mark(list);
            this.menu.model.setChoices(openracemenu.compat.Apprentice.key(kind.kind),this.label(kind),items);
        }
        this.menu.refresh();
    }
    // Apprentice's own category name (interface/translations/apprentice_*.txt), else English.
    function label(kind)
    {
        var field=openracemenu.Widgets.translator;if(field==undefined)return kind.fallback;
        var previous=field.text;field.text=kind.header;var out=field.text;field.text=previous;
        return out==undefined||out==""||out.charAt(0)=="$"?kind.fallback:out;
    }
    function mark(list)
    {
        var current=list.chosen!=undefined?list.chosen:list.defaultKey;
        for(var i=0;i<list.items.length;i++)list.items[i].active=list.items[i].key==current;
    }
    function choose(item)
    {
        var list=this.lists[item.kind];if(list==undefined)return;
        list.chosen=item.key;this.mark(list);this.menu.refresh();
    }
    // The current choices' names, for the identity line.
    function summary()
    {
        var out=[];var kinds=openracemenu.compat.Apprentice.KINDS;
        for(var k=0;k<kinds.length;k++){var list=this.lists[kinds[k].kind];if(list==undefined)continue;
            for(var i=0;i<list.items.length;i++)if(list.items[i].active)out.push(list.items[i].name);}
        return out;
    }
    // On close, as Apprentice does with RaceMenu: the new choice, else the previous one
    // again (an empty key when there is none) while its tracker global exists.
    function send()
    {
        var kinds=openracemenu.compat.Apprentice.KINDS;
        for(var k=0;k<kinds.length;k++){var list=this.lists[kinds[k].kind];if(list==undefined)continue;
            if(list.chosen!=undefined)this.menu.bridge.event(kinds[k].event,list.chosen,1);
            else if(list.tracked)this.menu.bridge.event(kinds[k].event,list.defaultKey,1);}
        this.lists={};
    }
}
