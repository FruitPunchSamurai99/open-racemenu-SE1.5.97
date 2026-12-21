// Reusable browser: item data and callbacks are supplied by the host movie.
class openrm.Details
{
    var root;var ui;var owner;var ready;var items;var filtered;var sources;var source;var query;var modQuery;var choosingMod;var selected;var cursor;var offset;var loaders;var searchPending;var window;
    var targetOffset;var pagePending;var rendering;var tags;var activeTags;var tagQuery;var choosingTags;var activeSources;var expanded;
    // Authored card grid: cards per row, rows on screen.
    var columns;var lines;
    function Details(movie){this.root=movie;this.ui=this.root.view;this.loaders=[];}
    function text(field,value){field.textAutoSize="shrink";value=String(value==undefined?"":value);// Skyrim translator lookup of "$<text>"; English stays when no entry exists.
        value=String(value);if(field.SetText==undefined&&value!=""&&value.charAt(0)!="$"&&value.indexOf("\n")<0&&isNaN(Number(value))){var key=value=="Name"||value=="Off"||value=="Options"||value=="Race"||value=="Weight"||value=="Ready Weapon"||value=="Shout"?"ORM_"+value:value;field.text="$"+key;if(field.text!="$"+key&&String(field.text).charAt(0)!="$")return;}if(field.SetText!=undefined)field.SetText(value);else field.text=value;}
    function bind(clip,label,method,data){this.text(clip.label,label);var indicator=clip.selection.indicator;if(indicator!=undefined){indicator._width=clip.label.textWidth+25;indicator._x=clip.label._x+clip.label._width/2;}clip.owner=this;clip.method=method;clip.data=data;clip.chosen=false;clip.useHandCursor=false;clip.onRelease=function(){this.owner[this.method](this.data);};clip.onRollOver=function(){this.gotoAndStop("Selected");};clip.onRollOut=function(){this.gotoAndStop(this.chosen?"Selected":"Default");};}
    function initialize(options,host)
    {
        this.owner=host;this.columns=0;var top=openrm.Layout.home(this.ui.card0).y;
        for(var c=0;c<60;c++)if(openrm.Layout.home(this.ui["card"+c]).y==top)this.columns++;
        this.lines=Math.round(openrm.ScrollBar.authored(this.ui.scrollbar)/(openrm.Layout.home(this.ui["card"+this.columns]).y-top));
        this.items=options.items;this.selected=options.selected;this.source="";this.activeSources=[];this.expanded={mods:false,tags:false};this.query="";this.modQuery="";this.tagQuery="";this.choosingMod=false;this.choosingTags=false;this.activeTags=[];this.cursor=0;this.offset=0;this.targetOffset=0;this.pagePending=false;this.ready=true;
        this.ui.owner=this;this.ui.onEnterFrame=function(){this.owner.checkLoads();};
        this.sources=[{name:"All mods",source:"",count:this.items.length}];
        for(var i=0;i<this.items.length;i++){var found=false;for(var j=1;j<this.sources.length;j++)if(this.sources[j].source==this.items[i].source){this.sources[j].count++;found=true;break;}if(!found)this.sources.push({name:this.items[i].source,source:this.items[i].source,count:1});}
        this.ui.tagLabel._visible=false;this.tags=[];
        for(var i=0;i<options.tags.length;i++)this.addTag(options.tags[i].name,options.tags[i].label);
        // SKEE already resolves EditorID/form identifiers and merges mod tags.
        // Preserve its names; undeclared assigned tags get a readable fallback.
        for(var i=0;i<this.items.length;i++)for(var t=0;t<this.items[i].tags.length;t++)this.addTag(this.items[i].tags[t]);
        this.tags.sortOn("label",Array.CASEINSENSITIVE);
        for(var i=0;i<this.items.length;i++){var item=this.items[i];item.tagSearch="";for(var t=0;t<this.tags.length;t++)if(this.hasTag(item,this.tags[t].name))item.tagSearch+=" "+this.tags[t].name+" "+this.tags[t].label;}
        openrm.Layout.capitals(this.ui.title);this.text(this.ui.title,options.title);openrm.Layout.applyCapitals(this.ui.title);
        this.ui.search.owner=this;this.ui.search.text="";this.ui.search.maxChars=128;
        this.ui.search.onChanged=function(){this.owner.query=this.text;this.owner.filter();};
        this.ui.search.onSetFocus=function(){this.owner.owner.onDetailTextInput(true);this.owner.ui.searchHint._visible=false;};
        this.ui.search.onKillFocus=function(){this.owner.owner.onDetailTextInput(false);this.owner.ui.searchHint._visible=this.text=="";};
        this.setupFilter();
        this.filter();this.owner.onDetailFiltersChanged();
    }
    function picking(){return this.choosingMod||this.choosingTags;}
    // Filter dropdown: SkyUI ColumnSelectButton + ColumnToggleList with ColumnToggleListEntry
    // rows (authored states "off" / "on"). "Everything" clears all filters; "Mods" and
    // "Tags" expand to multi-select lists: any chosen mod matches, all chosen tags are required.
    var filterRows;var filterOffset;var filterCursor;var filterListener;var keyCursor;
    function setupFilter()
    {
        var button=this.ui.filterButton;button.owner=this;button.useHandCursor=false;button.gotoAndStop("up");
        button.onRollOver=function(){this.gotoAndStop("over");};button.onRollOut=function(){this.gotoAndStop("up");};
        button.onPress=function(){this.gotoAndStop("down");};
        button.onRelease=function(){this.gotoAndStop("over");this.owner.toggleFilter();};button.onReleaseOutside=function(){this.gotoAndStop("up");};
        var menu=this.ui.filterMenu;menu._visible=false;menu.browser=this;this.filterOffset=0;this.filterCursor=-1;
        menu.onScrollTo=function(offset){this.browser.filterOffset=offset;this.browser.renderFilter();};
        this.filterListener={owner:this,onMouseDown:function(){var b=this.owner;var m=b.ui.filterMenu;
            if(m._visible&&!m.hitTest(_root._xmouse,_root._ymouse,true)&&!b.ui.filterButton.hitTest(_root._xmouse,_root._ymouse,true))b.closeFilter();}};
        Mouse.addListener(this.filterListener);
    }
    function filterOpen(){return this.ui.filterMenu._visible==true;}
    function buildFilter()
    {
        var rows=[{everything:true,label:"Everything",on:this.activeSources.length==0&&this.activeTags.length==0}];
        var count=function(n){return n?"  ("+n+")":"";};
        rows.push({section:"mods",label:(this.expanded.mods?"-  ":"+  ")+"Mods"+count(this.activeSources.length),on:this.activeSources.length>0});
        if(this.expanded.mods)for(var i=1;i<this.sources.length;i++)rows.push({mod:this.sources[i].source,label:"    "+this.sources[i].name+"  ("+this.sources[i].count+")",on:this.sourceActive(this.sources[i].source)});
        if(this.tags.length){
            rows.push({section:"tags",label:(this.expanded.tags?"-  ":"+  ")+"Tags"+count(this.activeTags.length),on:this.activeTags.length>0});
            if(this.expanded.tags)for(var t=0;t<this.tags.length;t++)rows.push({tag:this.tags[t].name,label:"    "+this.tags[t].label+"  ("+this.tagCount(this.tags[t].name)+")",on:this.tagActive(this.tags[t].name)});
        }
        this.filterRows=rows;
    }
    function toggleFilter(){if(this.filterOpen())this.closeFilter();else this.openFilter();}
    function openFilter()
    {
        Selection.setFocus(null);this.buildFilter();this.filterOffset=0;this.filterCursor=-1;
        for(var i=0;i<this.filterRows.length;i++)if(!this.filterRows[i].header){this.filterCursor=i;break;}
        this.ui.filterMenu._visible=true;this.renderFilter();this.owner.onDetailFiltersChanged();
    }
    function closeFilter(){this.ui.filterMenu._visible=false;this.owner.onDetailFiltersChanged();}
    function renderFilter()
    {
        var menu=this.ui.filterMenu;var rows=this.filterRows;var shown=Math.min(16,rows.length);var width=openrm.Layout.dropdown(menu,shown,rows.length>16);
        this.filterOffset=Math.max(0,Math.min(this.filterOffset,rows.length-shown));
        for(var k=0;k<16;k++){
            var row=menu["row"+k];var index=this.filterOffset+k;var d=rows[index];row._visible=d!=undefined;if(d==undefined)continue;
            row.gotoAndStop(d.on?"on":"off");openrm.Layout.dropdownRow(row,width);row.textField.text=this.translate(row.textField,d.label);
            row.textField._alpha=d.header?55:100;
            row.selectIndicator._visible=!d.header&&index==this.filterCursor;
            row.owner=this;row.index=index;row.useHandCursor=false;
            if(d.header){delete row.onRelease;delete row.onRollOver;continue;}
            row.onRollOver=function(){this.owner.filterCursor=this.index;this.owner.renderFilter();};
            row.onRelease=function(){this.owner.activateFilter(this.index);};
        }
        openrm.ScrollBar.update(menu.scrollbar,this.filterOffset,16,rows.length);
    }
    function translate(field,value){this.text(field,value);return field.text;}
    function activateFilter(index)
    {
        var d=this.filterRows[index];if(d==undefined||d.header)return;
        if(d.everything){this.activeSources=[];this.activeTags=[];}
        else if(d.section!=undefined)this.expanded[d.section]=!this.expanded[d.section];
        else if(d.mod!=undefined)this.toggleSource(d.mod);
        else if(d.tag!=undefined){var found=false;for(var i=0;i<this.activeTags.length;i++)if(this.same(this.activeTags[i],d.tag)){this.activeTags.splice(i,1);found=true;break;}if(!found)this.activeTags.push(d.tag);}
        this.filterCursor=index;this.filter();this.buildFilter();this.renderFilter();this.owner.onDetailFiltersChanged();
    }
    function moveFilter(delta)
    {
        var rows=this.filterRows;var i=this.filterCursor;
        do{i+=delta;}while(i>=0&&i<rows.length&&rows[i].header);
        if(i<0||i>=rows.length)return;
        this.filterCursor=i;if(i<this.filterOffset)this.filterOffset=i;else if(i>=this.filterOffset+16)this.filterOffset=i-15;
        if(this.filterCursor-1>=0&&rows[this.filterCursor-1].header&&this.filterCursor-1<this.filterOffset)this.filterOffset=this.filterCursor-1;
        this.renderFilter();
    }
    // The cards scroll row by row; the mod / tag picker scrolls entry by entry.
    function step(){return this.picking()?1:this.columns;}
    function visibleCount(){return this.picking()?9:this.columns*this.lines;}
    function maxOffset(){return Math.max(0,Math.ceil(this.filtered.length/this.step())*this.step()-this.visibleCount());}
    function scrollTo(offset)
    {
        var s=this.step();offset=Math.max(0,Math.min(this.maxOffset(),Math.round(offset/s)*s));
        if(offset==this.offset)return;
        this.offset=this.targetOffset=offset;this.pagePending=false;this.render(true);
    }
    function reveal(position)
    {
        var s=this.step();var row=Math.floor(position/s)*s;
        if(row<this.offset)this.offset=row;else if(row>=this.offset+this.visibleCount())this.offset=row-this.visibleCount()+s;
        this.offset=Math.max(0,Math.min(this.maxOffset(),this.offset));this.targetOffset=this.offset;this.pagePending=false;
    }
    function same(a,b){return typeof a=="string"&&typeof b=="string"&&a.toLowerCase()==b.toLowerCase();}
    function addTag(name,label)
    {
        if(typeof name!="string"||name=="")return;
        // Native source-plugin tags are represented by the separate mod filter.
        for(var i=1;i<this.sources.length;i++)if(this.same(name,this.sources[i].source))return;
        for(var i=0;i<this.tags.length;i++)if(this.same(name,this.tags[i].name))return;
        this.text(this.ui.tagLabel,typeof label=="string"&&label!=""?label:name);
        var display=this.ui.tagLabel.text;if(display==""||display.charAt(0)=="$")display=name;
        this.tags.push({name:name,label:display});
    }
    function hasTag(item,name){for(var i=0;i<item.tags.length;i++)if(this.same(item.tags[i],name))return true;return false;}
    function sourceActive(name){for(var i=0;i<this.activeSources.length;i++)if(this.activeSources[i]==name)return true;return false;}
    function toggleSource(name){for(var i=0;i<this.activeSources.length;i++)if(this.activeSources[i]==name){this.activeSources.splice(i,1);return;}this.activeSources.push(name);}
    function tagActive(name){for(var i=0;i<this.activeTags.length;i++)if(this.same(this.activeTags[i],name))return true;return false;}
    function matchesContext(item){return (this.activeSources.length==0||this.sourceActive(item.source))&&(String(item.name)+" "+String(item.source)+" "+String(item.tagSearch)).toLowerCase().indexOf(this.query.toLowerCase())>=0;}
    function matchesTags(item){for(var i=0;i<this.activeTags.length;i++)if(!this.hasTag(item,this.activeTags[i]))return false;return true;}
    function tagCount(name){var count=0;for(var i=0;i<this.items.length;i++)if(this.matchesContext(this.items[i])&&this.hasTag(this.items[i],name))count++;return count;}
    function filter()
    {
        this.filtered=[];var list=this.choosingMod?this.sources:this.choosingTags?this.tags:this.items;var q=(this.choosingMod?this.modQuery:this.choosingTags?this.tagQuery:this.query).toLowerCase();
        for(var i=0;i<list.length;i++){var d=list[i];if(this.picking()){if((d.name+" "+String(d.label)).toLowerCase().indexOf(q)>=0)this.filtered.push(d);}else if(this.matchesContext(d)&&this.matchesTags(d))this.filtered.push(d);}
        this.cursor=0;this.offset=0;
        if(!this.picking())for(var j=0;j<this.filtered.length;j++)if(this.filtered[j].index==this.selected){this.cursor=j;this.reveal(j);break;}
        this.targetOffset=this.offset;this.pagePending=false;this.render(true);
    }
    function addWindow(start,count)
    {
        for(var i=Math.max(0,start);i<Math.min(start+count,this.filtered.length);i++){
            var exists=false;for(var j=0;j<this.window.length;j++)if(this.window[j]==this.filtered[i]){exists=true;break;}
            if(!exists)this.window.push(this.filtered[i]);
        }
    }
    function render(requestImages)
    {
        this.rendering=true;
        var count=this.visibleCount();
        this.text(this.ui.mod.label,this.choosingMod?"<  Back to parts":this.activeSources.length==0?"All mods  >":this.activeSources.length==1?this.activeSources[0]+"  >":"Mods: "+this.activeSources.length+"  >");
        var tagLabel=this.activeTags.length==0?"All tags":this.activeTags.length==1?this.activeTagLabel():"Tags: "+this.activeTags.length;
        this.text(this.ui.tag.label,this.choosingTags?"<  Show parts":this.tags.length==0?"No tags":tagLabel+"  >");this.ui.tag._alpha=this.tags.length?100:35;
        this.ui.searchHint._visible=this.ui.search.text==""&&!this.editing();
        this.ui.empty._visible=this.filtered.length==0;this.text(this.ui.empty,"No matches. Change tags, mod filter or search.");
        // SkyUI scrollbar in rows (cards) or entries (picker).
        this.ui.browser=this;this.ui.onScrollTo=function(row){var b=this.browser;b.scrollTo(row*b.step());};
        var s=this.step();
        openrm.ScrollBar.update(this.ui.scrollbar,this.offset/s,count/s,Math.ceil(this.filtered.length/s));
        for(var j=0;j<9;j++){
            var row=this.ui["modRow"+j];row._visible=this.picking()&&j+this.offset<this.filtered.length;
            if(row._visible){var d=this.filtered[this.offset+j];this.bind(row,this.choosingTags?d.label:d.name,this.choosingTags?"chooseTag":"chooseMod",d);row.chosen=this.choosingTags&&this.tagActive(d.name);this.text(row.value,this.choosingTags?(row.chosen?"On  |  ":"")+this.tagCount(d.name):d.count);row.gotoAndStop(row.chosen||this.offset+j==this.cursor?"Selected":"Default");}
        }
        this.window=[];
        if(!this.picking()){
            // Visible rows first, then two rows ahead and one behind for row scrolling.
            this.addWindow(this.offset,count+2*this.columns);this.addWindow(this.offset-this.columns,this.columns);
        }
        for(var s=0;s<60;s++){
            var slot=this.ui["card"+s];slot._visible=false;var keep=false;
            for(var k=0;k<this.window.length;k++)if(slot.resident&&slot.data==this.window[k])keep=true;
            if(!keep){if(slot.resident){slot.data.cache.url=undefined;slot.data.cache.state=undefined;}this.releaseImage(slot,s);slot.resident=false;}
        }
        for(var i=0;i<this.window.length;i++){
            var entry=this.window[i];var card=undefined;
            for(var j=0;j<60;j++)if(this.ui["card"+j].resident&&this.ui["card"+j].data==entry){card=this.ui["card"+j];break;}
            if(card==undefined)for(var j=0;j<60;j++)if(!this.ui["card"+j].resident){card=this.ui["card"+j];card.resident=true;card.data=entry;break;}
            var position=0;for(var p=0;p<this.filtered.length;p++)if(this.filtered[p]==entry){position=p;break;}
            card._visible=position>=this.offset&&position<this.offset+count;
            if(card._visible){var place=openrm.Layout.home(this.ui["card"+(position-this.offset)]);card._x=place.x;card._y=place.y;}
            card.owner=this;card.position=position;card.useHandCursor=false;
            if(card._visible){
                this.text(card.label,entry.name);this.text(card.source,entry.source);this.text(card.badge,entry.index==this.selected?"SELECTED":"");
                card.gotoAndStop(entry.index==this.selected?"Selected":this.keyCursor&&position==this.cursor?"Hover":"Default");
                card.onRelease=function(){this.owner.choose(this.position);};
                card.onRollOver=function(){this.owner.keyCursor=false;this.gotoAndStop("Hover");this.owner.describe(this.data);};
                card.onRollOut=function(){this.gotoAndStop(this.data.index==this.owner.selected?"Selected":"Default");this.owner.describeSelected();};
            }
        }
        this.ui.retry._visible=!this.picking();this.updateImages();this.describeSelected();
        if(this.choosingTags)this.message("All selected tags required  |  "+this.activeTags.length+" active");
        this.rendering=false;
        if(requestImages)this.owner.onDetailPage(this.window);
    }
    function tryPage()
    {
        if(!this.ready||this.rendering||!this.pagePending||this.picking())return false;
        for(var i=0;i<60;i++){
            var card=this.ui["card"+i];if(!card.resident||card.position<this.targetOffset||card.position>=this.targetOffset+this.visibleCount()-this.step())continue;
            if(card.imageState=="loaded"||card.imageState=="failed")continue;
            // A genuinely unavailable/unbaked asset must not trap navigation.
            if(card.url==undefined&&(card.data.cache.state=="No preview"||card.data.cache.state=="Preparing..."))continue;
            return false;
        }
        this.offset=this.targetOffset;this.pagePending=false;this.render(true);return true;
    }
    function checkLoads()
    {
        if(!this.ready)return;
        for(var i=0;i<60;i++){var card=this.ui["card"+i];if(card.imageState=="loading"&&getTimer()-card.loadStarted>5000)card.imageListener.onLoadError();}
        this.tryPage();
    }
    function releaseImage(card,index)
    {
        card.imageGeneration=card.imageGeneration==undefined?1:card.imageGeneration+1;
        card.url=undefined;card.imageState=undefined;
        if(this.loaders[index]!=undefined){this.loaders[index].removeListener(card.imageListener);this.loaders[index].unloadClip(card.image);this.loaders[index]=undefined;}
        card.imageListener=undefined;card.image._visible=false;
    }
    function updateImages()
    {
        for(var i=0;i<60;i++){
            var card=this.ui["card"+i];var url=card.resident?card.data.cache.url:undefined;
            if(card.url==url&&url!=undefined)continue;
            this.releaseImage(card,i);
            var state=card.data.cache.state;
            // Waiting for the cache or the image: the spinner. A final state: its text.
            var busy=url!=undefined||state==undefined||state=="Preparing...";
            card.url=url;card.spinner._visible=busy;card.placeholder._visible=!busy;
            if(!busy)this.text(card.placeholder,state=="Ready"?"Image unavailable":state);
            if(url==undefined)continue;
            card.imageState="loading";card.loadStarted=getTimer();
            var listener={owner:this,card:card,url:url,generation:card.imageGeneration};
            listener.onLoadInit=function(clip){if(!this.owner.ready||this.card.url!=this.url||this.card.imageGeneration!=this.generation)return;var area=openrm.Layout.area(this.card.imageArea);clip._width=area.w;clip._height=area.h;clip._visible=true;this.card.imageState="loaded";this.card.placeholder._visible=false;this.card.spinner._visible=false;};
            listener.onLoadError=function(){if(!this.owner.ready||this.card.url!=this.url||this.card.imageGeneration!=this.generation)return;this.card.imageState="failed";this.card.image._visible=false;this.card.spinner._visible=false;this.card.placeholder._visible=true;this.owner.text(this.card.placeholder,"Image unavailable");};
            card.imageListener=listener;
            var loader=new MovieClipLoader();loader.addListener(listener);this.loaders[i]=loader;if(!loader.loadClip(url,card.image))listener.onLoadError();
        }
    }
    // The host shows the part in its bottom-right status box ("Plugin (Part)").
    function describe(d){if(typeof this.owner.onDetailDescribe=="function")this.owner.onDetailDescribe(d);}
    function describeSelected(){for(var i=0;i<this.items.length;i++)if(this.items[i].index==this.selected){this.describe(this.items[i]);return;}this.describe(undefined);}
    function message(value){this.text(this.ui.message,value);}
    function choose(position){if(this.filtered[position]==undefined)return;if(this.choosingMod){this.chooseMod(this.filtered[position]);return;}if(this.choosingTags){this.chooseTag(this.filtered[position]);return;}this.cursor=position;this.owner.onDetailPreview(this.filtered[position]);}
    function setSelected(value){this.selected=value;this.render(false);}
    function switchPicker(kind){Selection.setFocus(null);this.choosingMod=kind=="mods";this.choosingTags=kind=="tags";this.ui.search.text=this.choosingMod?this.modQuery:this.choosingTags?this.tagQuery:this.query;this.filter();this.owner.onDetailFiltersChanged();}
    // M / T (gamepad Y / X) open the filter dropdown that replaced the mod and tag pickers.
    function toggleMods(){this.toggleFilter();}
    function toggleTags(){this.toggleFilter();}
    function leavePicker(){this.switchPicker("");}
    function chooseMod(d){if(d==undefined)return;this.activeSources=d.source==""?[]:[d.source];this.leavePicker();}
    function activeTagLabel(){for(var i=0;i<this.tags.length;i++)if(this.same(this.tags[i].name,this.activeTags[0]))return this.tags[i].label;return this.activeTags[0];}
    function chooseTag(d){if(d==undefined)return;var found=false;for(var i=0;i<this.activeTags.length;i++)if(this.same(this.activeTags[i],d.name)){this.activeTags.splice(i,1);found=true;break;}if(!found)this.activeTags.push(d.name);this.render(false);this.owner.onDetailFiltersChanged();}
    function clearTags(){this.activeTags=[];this.filter();this.owner.onDetailFiltersChanged();}
    // PgUp / PgDn scroll a screen less one row, the wheel one row.
    function page(delta){this.scrollTo(this.offset+delta*(this.visibleCount()-this.step()));}
    function wheel(delta){
        if(this.filterOpen()){this.filterOffset+=delta>0?-1:1;this.renderFilter();return;}
        if(openrm.Layout.over(this.ui,this.ui.background,0))this.scrollTo(this.offset+(delta>0?-1:1)*this.step());}
    function retry(){for(var c=0;c<60;c++){var card=this.ui["card"+c];if(card.imageState=="failed")this.releaseImage(card,c);}this.updateImages();this.owner.onDetailPage(this.window);}
    function apply(){this.owner.onDetailApply();}
    // A / Enter: a pre-selected (keyboard / controller) part is previewed first; on the
    // previewed part it applies.
    function primary(){
        if(this.filterOpen()){this.activateFilter(this.filterCursor);return;}
        if(this.picking()){this.choose(this.cursor);return;}
        var d=this.filtered[this.cursor];
        if(d!=undefined&&d.index!=this.selected){this.choose(this.cursor);this.render(false);}else this.apply();
    }
    // Back keeps the previewed part: Tab / Esc / B close the browser with the selection.
    function cancel(){if(this.filterOpen())this.closeFilter();else if(this.picking())this.leavePicker();else this.owner.onDetailApply();}
    function original(){if(this.choosingTags)this.clearTags();else this.owner.onDetailOriginal();}
    function editing(){return Selection.getFocus()==String(this.ui.search);}
    function handleInput(details,code)
    {
        if(details.value=="keyUp"){if(code==32&&this.searchPending){this.searchPending=false;Selection.setFocus(this.ui.search);}return;}
        var nav=details.navEquivalent;
        if(this.editing()){
            if(code==13||code==27||code==9||(nav=="gamepad_B"||nav=="tab"||nav=="escape-gamepad_B")){Selection.setFocus(null);this.owner.onDetailTextInput(false);}return;
        }
        if(code==27||code==9||(nav=="gamepad_B"||nav=="tab"||nav=="escape-gamepad_B")){if(details.value=="keyDown")this.cancel();return;}
        if(this.filterOpen()&&details.value!="keyUp"){
            var fd=code==38||code==87||nav=="up"?-1:code==40||code==83||nav=="down"?1:0;
            if(fd!=0){this.moveFilter(fd);return;}
            if(code==37||code==39||code==65||code==68||nav=="left"||nav=="right")return;
        }
        if(code==32){this.searchPending=true;return;}
        if(code==70||code==77||nav=="gamepad_Y"){if(details.value=="keyDown")this.toggleFilter();return;}
        if(code==84){if(details.value=="keyDown")this.toggleFilter();return;}
        if(code==13||nav=="gamepad_A"||details.ormControl=="Activate"){if(details.value=="keyDown")this.primary();return;}
        // RaceMenu panels page their list with PgUp / PgDn.
        if(code==33||code==34){this.page(code==33?-1:1);return;}
        // Backspace (controller: Back, handled by the host) restores the part from before opening.
        if(code==8&&details.value=="keyDown"){this.original();return;}
        var delta=code==37||code==65||nav=="left"?-1:code==39||code==68||nav=="right"?1:code==38||code==87||nav=="up"?-(this.picking()?1:4):code==40||code==83||nav=="down"?(this.picking()?1:4):0;
        // Arrows / D-pad only pre-select (like mouse hover); A previews, A again applies.
        if(delta!=0&&this.filtered.length>0){this.cursor=Math.max(0,Math.min(this.filtered.length-1,this.cursor+delta));this.keyCursor=true;this.reveal(this.cursor);this.render(true);if(!this.picking())this.describe(this.filtered[this.cursor]);}
    }
    function dispose(){this.ready=false;delete this.ui.onEnterFrame;if(this.filterListener!=undefined){Mouse.removeListener(this.filterListener);this.filterListener=undefined;}Selection.setFocus(null);for(var i=0;i<60;i++)this.releaseImage(this.ui["card"+i],i);this.loaders=[];this.owner.onDetailTextInput(false);}
}
