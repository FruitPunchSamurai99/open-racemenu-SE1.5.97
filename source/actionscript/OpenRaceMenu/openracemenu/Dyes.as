class openracemenu.Dyes
{
    var menu;var bridge;var actor;var item;var layers;var supplies;var mask;
    function Dyes(owner){this.menu=owner;this.bridge=owner.bridge;this.actor=20;}
    function show()
    {
        var items=this.bridge.dye("GetDyeableItems",[this.actor]);if(items==undefined)items=[];
        this.supplies=this.bridge.dye("GetDyeItems",[this.actor]);if(this.supplies==undefined)this.supplies=[];
        this.menu.leftList.show("Equipment dyes",items,this,"chooseItem",0);
    }
    function chooseItem(value)
    {
        this.item=value;this.layers=[];for(var i=0;i<this.item.colors.length;i++)this.layers.push({name:"Layer "+(i+1),tint:{color:this.item.colors[i]},layer:i,controlScope:this,colorAction:"openLayerPicker"});
        this.layers.push({name:"Reset all layers",reset:true});this.menu.leftList.show(this.item.name,this.layers,this,"chooseLayer",1);
    }
    function openLayerPicker(d){this.mask=d.layer;this.chooseColor({custom:true});}
    function chooseLayer(d)
    {
        if(d.reset){this.menu.confirm("Reset dyes?",this.item.name,this,"resetAll");return;}
        this.mask=d.layer;
        var rows=[{name:"Custom color",custom:true},{name:"Reset this layer",reset:true}];
        for(var i=0;i<this.supplies.length;i++)for(var j=0;j<this.supplies[i].colors.length;j++)rows.push({name:this.supplies[i].name,tint:{color:this.supplies[i].colors[j]},color:this.supplies[i].colors[j]});
        this.menu.leftList.show("Dye layer "+(this.mask+1),rows,this,"chooseColor",2);
    }
    function chooseColor(d)
    {
        if(d.reset){this.bridge.dye("SetItemDyeColor",[this.actor,this.item,this.mask,null]);this.item.colors[this.mask]=null;this.chooseItem(this.item);}
        else if(d.custom)this.menu.colors.picker(this.item.colors[this.mask],this,"setColor",{actor:this.actor,item:this.item,mask:this.mask},"previewColor");
        else this.setColor(d.color);
    }
    function previewColor(value,context){this.bridge.dye("SetItemDyeColor",[context.actor,context.item,context.mask,value]);context.item.colors[context.mask]=value;}
    function setColor(value,context){if(context==undefined)context={actor:this.actor,item:this.item,mask:this.mask};this.previewColor(value,context);if(this.menu.leftList.active())this.chooseItem(context.item);}
    function resetAll(){var values=[];for(var i=0;i<this.item.colors.length;i++)values.push(null);this.bridge.dye("SetItemDyeColors",[this.actor,this.item,values]);this.item.colors=values;this.chooseItem(this.item);}
}
