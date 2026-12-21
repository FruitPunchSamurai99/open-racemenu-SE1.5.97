// Embedded Colors / Dyes pages. Backend operations stay in Colors and Dyes.
class openracemenu.LeftList
{
    var menu;var pages;var depth;
    function LeftList(owner){this.menu=owner;this.pages=[];this.depth=0;}
    function active(){var c=String(this.menu.model.category);return this.menu.mode==0&&(c.substr(0,7)=="colors:"||c=="dyes");}
    function current(){return this.pages[this.depth];}
    function show(title,items,scope,method,level)
    {
        var m=this.menu;if(m.modal!=undefined)m.closeDialog(true);
        Selection.setFocus(null);m.bridge.textInput(false);m.endSliderDrag();m.flush();
        this.pages.length=level+1;this.depth=level;
        this.pages[level]={title:title,items:items,scope:scope,method:method,query:"",offset:0,selected:0};
        m.ui.settings.search.text="";m.focusPanel=0;m.refresh();
    }
    function filter()
    {
        var p=this.current();var rows=[];var q=p.query.toLowerCase();
        for(var i=0;i<p.items.length;i++)if(String(p.items[i].name).toLowerCase().indexOf(q)>=0)rows.push(p.items[i]);
        return rows;
    }
    // The page's rows; a submenu ends with "< Back" as a row of its own (D-pad / Enter).
    function visible(){var rows=this.filter();if(this.depth>0)rows.push({name:"< Back",back:true});return rows;}
    function search(value){var p=this.current();p.query=value;p.offset=p.selected=0;this.menu.refresh();}
    function render()
    {
        var m=this.menu;var p=this.current();var panel=m.ui.settings;
        if(this.depth==0&&String(m.model.category).substr(0,7)=="colors:")p.items=m.colors.entries(String(m.model.category).substr(7));
        var rows=this.visible();m.activeSlider=undefined;
        openracemenu.Widgets.title(panel.title,p.title);
        panel.raceDescription._visible=panel.raceDescriptionRule._visible=panel.descriptionScroll._visible=false;m.showRaceSkills([]);
        p.offset=Math.max(0,Math.min(p.offset,Math.max(0,rows.length-20)));p.selected=Math.max(0,Math.min(p.selected,rows.length-1));
        openracemenu.Widgets.list(panel,rows,p.offset,20,p.selected,this,"choose");
        panel.sectionBack._visible=false;
        m.ui.details._visible=false;m.searchAppearance();
    }
    function choose(item){if(item.back){this.back();return;}var p=this.current();if(item!=undefined&&!item.disabled)p.scope[p.method](item);}
    function hoverRow(clip,index){var p=this.current();p.selected=p.offset+index;return true;}
    function activate(){this.choose(this.visible()[this.current().selected]);}
    // RaceMenu Wait control (onItemPressSecondary): the row's texture chooser.
    function secondary(){var d=this.visible()[this.current().selected];if(d!=undefined&&!d.disabled&&d.textureAction!=undefined)d.controlScope[d.textureAction](d);}
    function scroll(delta){this.current().offset-=delta*3;this.render();}
    function navigate(delta)
    {
        var p=this.current();var rows=this.visible();p.selected=Math.max(0,Math.min(rows.length-1,p.selected+delta));
        if(p.selected<p.offset)p.offset=p.selected;if(p.selected>=p.offset+20)p.offset=p.selected-19;this.render();
    }
    function back()
    {
        if(this.depth>0){--this.depth;this.menu.ui.settings.search.text=this.current().query;this.menu.refresh();}
        else this.menu.chooseCategory({key:"all"});
    }
}
