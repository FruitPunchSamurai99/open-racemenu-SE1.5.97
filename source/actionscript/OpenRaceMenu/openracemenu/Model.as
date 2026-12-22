class openracemenu.Model
{
    var sliders;
    var categories;
    var limited;
    var races;
    var raceForms;
    var selected;
    var offset;
    var query;
    var category;
    var modifiedOnly;
    var playerName;
    var raceName;
    var skippedRecords;var generation;var categoryGeneration;var nextCustomId;var lastError;var presetSlot;
    // Lists that behave like the race list (one entry is chosen), keyed by category:
    // Apprentice's classes and traits. choiceCategories keeps their order after Race.
    var choices;var choiceCategories;
    function Model()
    {
        this.sliders=[]; this.categories=[{name:"All",key:"all",flag:0}]; this.races=[]; this.raceForms=[];
        this.choices={};this.choiceCategories=[];
        this.selected=0; this.offset=0; this.query=""; this.category="all"; this.modifiedOnly=false;
        this.playerName=""; this.raceName="";
        this.limited=false;this.generation=0;this.categoryGeneration=0;this.nextCustomId=1000;this.presetSlot=0;
    }
    static function numeric(value){return value!=undefined&&String(value).split(" ").join("").split("\t").join("").split("\r").join("").split("\n").join("")!=""&&isFinite(Number(value));}
    function reject(message){this.lastError=message;return false;}
    function setCategories(args)
    {
        this.lastError=undefined;
        if(args.length%2!=0)return this.reject("SetCategoriesList: incomplete record");
        var next=[{name:"All",key:"all",flag:0}];var race={name:"Race",key:"race",flag:0};
        for(var i=0;i+1<args.length;i+=2) {
            var named=args[i]!=undefined&&String(args[i])!="";
            // Skyrim's limited menu (Looks Menu, face sculptor) sends Race without a name:
            // the race cannot be changed there. Race and the choices beside it (Apprentice's
            // class and trait, hidden there by Apprentice too) get no category.
            if(Number(args[i+1])==2){if(named)race.name=args[i];else race=undefined;continue;}
            if(!named||!openracemenu.Model.numeric(args[i+1]))return this.reject("SetCategoriesList: invalid category");
            next.push({name:args[i],flag:Number(args[i+1]),key:"native:"+args[i+1]});
        }
        this.limited=race==undefined;
        if(!this.limited){next.splice(1,0,race);for(var c=0;c<this.choiceCategories.length;c++)next.splice(2+c,0,this.choiceCategories[c]);}
        this.categories=next;this.categoryGeneration++;this.category="all";this.offset=0;this.selected=0;return true;
    }
    // A choice list and its category, which follows Race (and the choice categories before it).
    function setChoices(key,name,items)
    {
        this.choices[key]=items;
        for(var i=0;i<this.choiceCategories.length;i++)if(this.choiceCategories[i].key==key){this.choiceCategories[i].name=name;return;}
        var entry={name:name,key:key,flag:0};this.choiceCategories.push(entry);
        if(this.limited)return;
        var at=this.categories.length;
        for(var j=0;j<this.categories.length;j++)if(this.categories[j].key=="race")at=j+1+this.choiceCategories.length-1;
        this.categories.splice(Math.min(at,this.categories.length),0,entry);this.categoryGeneration++;
    }
    // The race list and the choice lists: their entries are chosen, never adjusted.
    function isChoice(){return this.category=="race"||this.choices[this.category]!=undefined;}
    function setNative(args)
    {
        this.lastError=undefined;
        // RaceMenu accepts each record on its own: an invalid record is skipped,
        // never the whole list. lastError reports the first skipped record.
        var skipped=0;
        var next=[];var ids={};
        for(var i=0;i+7<args.length;i+=8) {
            var s={name:String(args[i]),flag:Number(args[i+1]),callback:String(args[i+2]),
                min:Number(args[i+3]),max:Number(args[i+4]),value:Number(args[i+5]),
                step:Number(args[i+6]),id:Number(args[i+7]),key:"native:"+args[i+7],addon:false,order:i/8,priority:0};
            var context="SetOptionSliders: record "+(i/8+1)+" ("+s.name+", id "+s.id+"): ";
            var fields=["name","flag","callback","min","max","value","step","id"];
            var bad=undefined;for(var n=1;n<8;n++)if(bad==undefined&&n!=2&&!openracemenu.Model.numeric(args[i+n]))bad="invalid "+fields[n];
            if(bad==undefined&&(args[i]==undefined||s.name==""))bad="missing name";
            if(bad==undefined&&(args[i+2]==undefined||s.callback==""))bad="missing callback";
            if(bad==undefined&&(s.max<s.min||s.step<0))bad="invalid range or step";
            // Native Sex uses the signed sentinel -1; array-backed sliders start
            // at 0. Keep backend IDs opaque and pass them through unchanged.
            if(bad==undefined&&Math.floor(s.id)!=s.id)bad="non-integer id";
            if(bad==undefined&&ids[s.key])bad="duplicate id";
            if(bad!=undefined){if(this.lastError==undefined)this.lastError=context+bad;skipped++;continue;}
            ids[s.key]=true;s.initial=s.value;next.push(s);
        }
        if(next.length==0&&args.length>=8)return this.reject(this.lastError==undefined?"SetOptionSliders: no valid record":this.lastError);
        this.skippedRecords=skipped;this.sliders=next;this.generation++;this.nextCustomId=1000;
        // A race change makes the game resend every slider; the race list itself is
        // unchanged, so its selection stays on the clicked race instead of the top row.
        if(!this.isChoice()){this.selected=0;this.offset=0;}
        return true;
    }
    function setRaces(args)
    {
        this.lastError=undefined;if(args.length%3!=0)return this.reject("SetRaceList: incomplete record");
        var next=[];
        for(var i=0;i+2<args.length;i+=3){
            if(!openracemenu.Model.numeric(args[i+2]))return this.reject("SetRaceList: invalid selection");
            next.push({name:args[i],description:args[i+1],active:Number(args[i+2])>0,index:i/3});
        }
        this.races=next;this.bindRaceForms();return true;
    }
    function addCategories(args)
    {
        for(var i=0;i<args.length;i++) {
            var f=String(args[i]).split(";;");if(f.length<2||f[0]=="") continue;
            var exists=false;
            for(var j=0;j<this.categories.length;j++) if(this.categories[j].key==f[0]) {this.categories[j].name=f[1];this.categories[j].priority=openracemenu.Bridge.finite(f[2],0);exists=true;}
            if(!exists) this.categories.push({key:f[0],name:f[1],priority:openracemenu.Bridge.finite(f[2],0),extra:true,flag:0});
        }
        var normal=[];var extra=[];for(var k=0;k<this.categories.length;k++){if(this.categories[k].extra)extra.push(this.categories[k]);else normal.push(this.categories[k]);}extra.sortOn("priority",Array.NUMERIC);this.categories=normal.concat(extra);
    }
    function addSliders(args)
    {
        for(var i=0;i<args.length;i++) {
            var f=String(args[i]).split(";;");if(f.length<7||f[0]==""||f[2]=="") continue;
            var s={name:f[0],flag:Number(f[1]),callback:f[2],min:Number(f[3]),max:Number(f[4]),
                step:Number(f[5]),value:Number(f[6]),category:f[7],tags:f[7]==undefined||f[7]==""?[]:f[7].split("|"),priority:openracemenu.Bridge.finite(f[8],0),addon:true,order:this.sliders.length};
            var valid=true;for(var n=1;n<7;n++)if(n!=2&&!openracemenu.Model.numeric(f[n]))valid=false;
            if(!valid||s.max<s.min||s.step<0)continue;
            s.initial=s.value;
            s.id=this.nextCustomId++;s.key="addon:"+this.generation+":"+s.id;this.sliders.push(s);
        }
    }
    function parameters(args)
    {
        return this.parameterBatch([args]);
    }
    function parametersEx(args)
    {
        this.lastError=undefined;if(args.length!=6)return this.reject("Slider parameters: expected six lists");
        var columns=[];for(var j=0;j<6;j++)columns[j]=String(args[j]).split(";;");
        for(var j=1;j<6;j++)if(columns[j].length!=columns[0].length)return this.reject("Slider parameters: unequal list lengths");
        var rows=[];for(var i=0;i<columns[0].length;i++)rows.push([columns[0][i],columns[1][i],columns[2][i],columns[3][i],columns[4][i],columns[5][i]]);
        return this.parameterBatch(rows);
    }
    function parameterBatch(rows)
    {
        this.lastError=undefined;var plans={};var refresh=false;
        for(var r=0;r<rows.length;r++){
            var a=rows[r];if(a.length<5||String(a[0])==""){this.skipRow("Slider parameters: incomplete record");continue;}
            var flags=a.length>5?Number(a[5]):0;
            if((a.length>5&&!openracemenu.Model.numeric(a[5]))||!isFinite(flags)||flags<0||flags>31||Math.floor(flags)!=flags){this.skipRow("Slider parameters: invalid ignore mask");continue;}
            var invalid=false;for(var n=1;n<=4;n++)if(!(flags&(1<<n))&&!openracemenu.Model.numeric(a[n]))invalid=true;
            if(invalid){this.skipRow("Slider parameters: invalid number");continue;}
            for(var i=0;i<this.sliders.length;i++)if(this.sliders[i].addon&&String(this.sliders[i].callback).toLowerCase()==String(a[0]).toLowerCase()){
                var s=plans[i]==undefined?this.sliders[i]:plans[i];
                var p={min:flags&2?s.min:Number(a[1]),max:flags&4?s.max:Number(a[2]),step:flags&8?s.step:Number(a[3]),value:flags&16?s.value:Number(a[4])};
                if(p.max<p.min||p.step<0){this.skipRow("Slider parameters: invalid range");break;}
                plans[i]=p;if(!(flags&1))refresh=true;break;
            }
        }
        for(var key in plans){var p=plans[key];var s=this.sliders[Number(key)];s.min=p.min;s.max=p.max;s.step=p.step;s.value=p.value;}
        return refresh;
    }
    function skipRow(message){if(this.lastError==undefined)this.lastError=message;}
    function bindRaceForms()
    {
        // The native list has no FormID. Same-named list rows take same-named
        // playable races in data order; with any other count nothing is bound.
        for(var i=0;i<this.races.length;i++){
            var race=this.races[i];var all=[];var playable=[];
            for(var j=0;j<this.raceForms.length;j++)if(this.raceForms[j].fullName==race.name){all.push(this.raceForms[j].formId);if(this.raceForms[j].playable)playable.push(this.raceForms[j].formId);}
            var names=0;var before=0;for(var k=0;k<this.races.length;k++)if(this.races[k].name==race.name){if(k<i)before++;names++;}
            var match=all.length==names?all:playable.length==names?playable:undefined;
            race.formId=match!=undefined?match[before]:undefined;
        }
    }
    function filtered()
    {
        var out=[];var flag=0;
        for(var i=0;i<this.categories.length;i++) if(this.categories[i].key==this.category)flag=this.categories[i].flag;
        var choice=this.isChoice();
        var source=this.category=="race"?this.races:choice?this.choices[this.category]:this.sliders;
        for(var j=0;j<source.length;j++) {
            var s=source[j];
            var tagged=false;for(var t=0;t<s.tags.length;t++)if(s.tags[t]==this.category)tagged=true;
            if(this.category!="all"&&!choice&&!tagged&&s.category!=this.category&&(!flag||!(s.flag&flag))) continue;
            if(!choice&&this.modifiedOnly&&s.value==s.initial) continue;
            if(this.query!="" && String(s.name).toLowerCase().indexOf(this.query.toLowerCase())<0) continue;
            out.push(s);
        }
        if(!choice)out.sort(function(a,b){return a.priority==b.priority?a.order-b.order:a.priority-b.priority;});
        return out;
    }
    static function quantize(s,value)
    {
        var n=openracemenu.Bridge.finite(value,s.value);
        if(s.step>0) n=s.min+Math.round((n-s.min)/s.step)*s.step;
        return Math.max(s.min,Math.min(s.max,Math.round(n*1000000)/1000000));
    }
}
