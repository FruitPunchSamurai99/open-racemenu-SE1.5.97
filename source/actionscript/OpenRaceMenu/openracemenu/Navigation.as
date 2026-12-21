class openracemenu.Navigation
{
    var menu; var offset; var activeKey; var categoryGeneration; var rows;
    // Authored rows row0..row19, down to the panel bottom like the slider list.
    function Navigation(owner){this.menu=owner;this.offset=0;this.rows=20;}
    function render()
    {
        var m=this.menu;var panel=m.ui.navigation;
        panel._visible=m.mode==0&&m.modal.kind!="details";if(!panel._visible)return;
        var categories=m.categoryEntries();var active=0;
        for(var i=0;i<categories.length;i++)if(categories[i].key==m.model.category)active=i;
        // A deliberate category change reveals its row. Scrolling the list
        // itself never chooses a category or changes a slider value.
        if(this.activeKey!=m.model.category||this.categoryGeneration!=m.model.categoryGeneration){
            if(active<this.offset)this.offset=active;
            if(active>=this.offset+this.rows)this.offset=active-this.rows+1;
            this.activeKey=m.model.category;this.categoryGeneration=m.model.categoryGeneration;
        }
        this.offset=Math.max(0,Math.min(this.offset,Math.max(0,categories.length-this.rows)));
        openracemenu.Widgets.list(panel,categories,this.offset,this.rows,active,m,"chooseCategory");
        for(var r=0;r<this.rows&&r+this.offset<categories.length;r++)
            openracemenu.Widgets.categoryText(panel["row"+r].label,categories[r+this.offset].name);
        if(m.textSetting("uppercaseCategories"))for(var u=0;u<this.rows&&u+this.offset<categories.length;u++)openracemenu.Widgets.upper(panel["row"+u]);
        // The SkyUI scrollbar replaces the page buttons and the counter.
        panel.position._visible=false;panel.previous._visible=false;panel.next._visible=false;
    }
    function scroll(delta){this.offset-=delta*3;this.render();}
    function page(direction){this.offset+=direction*this.rows;this.render();}
}
