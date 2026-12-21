// Adapter for Skyrim's imported TextEntryClip, not a replacement text widget.
class openracemenu.TextEntry
{
    var callback;
    var menu; var ui; var field; var active; var configured; var loading; var loader; var pending;
    // Frames "Plain", "Message", "LongMessage": where the input starts below the text.
    var places; var place;
    function TextEntry(owner)
    {
        this.menu=owner;this.ui=owner.ui.textEntry;this.active=false;
        this.ui._visible=false;
    }
    function mount()
    {
        if(this.configured||this.loading)return;
        if(this.place==undefined){
            this.place=openrm.Layout.home(this.ui);this.places=openrm.Layout.poses(this.ui,["Plain","Message","LongMessage"],["entryArea"]);
            openrm.Layout.area(this.ui.entryArea);this.ui._x=-2500;
        }
        this.loading=true;this.loader=new MovieClipLoader();var listener={owner:this};
        listener.onLoadInit=function(clip){
            // The library's root contains an unnamed example instance. Keep
            // that hidden and instantiate its genuine exported component.
            for(var key in clip)if(typeof clip[key]=="movieclip"&&clip[key]._parent==clip)clip[key]._visible=false;
            this.owner.ui.entry=clip.attachMovie("TextEntryClip","entry",100);
            this.owner.ui.entry._x=this.owner.places.Plain.entryArea.x;clip.owner=this.owner;
            clip.onEnterFrame=function(){if(this.entry.TextInputInstance.textField!=undefined){delete this.onEnterFrame;this.owner.loaded();}};
        };
        listener.onLoadError=function(){this.owner.loading=false;if(this.owner.active)this.owner.menu.closeDialog();this.owner.menu.status("Could not load TextEntry.swf - reopen the input to retry");};
        this.loader.addListener(listener);this.loader.loadClip("TextEntry.swf",this.ui.library);
    }
    function loaded()
    {
        this.loading=false;
        this.field=this.ui.entry.TextInputInstance;
        this.ui.entry.SetupButtons();
        this.ui.entry.addEventListener("nameChange",this,"onResult");
        this.configured=true;this.setPlatform();
        if(this.pending!=undefined){var request=this.pending;this.pending=undefined;this.open.apply(this,request);}
    }
    function setPlatform(){this.ui.entry.SetPlatform(this.menu.platform,this.menu.ps3);}
    function open(title,value,message,maxChars,restrict,callback)
    {
        this.active=true;this.callback=callback;
        if(!this.configured){this.pending=[title,value,message,maxChars,restrict,callback];this.mount();return;}
        this.ui.title.text=title;this.ui.message.text=message;
        this.ui.message._visible=message!="";
        var frame=message==""?"Plain":this.ui.message.textHeight>24?"LongMessage":"Message";
        var y=this.places[frame].entryArea.y;this.ui.gotoAndStop(frame);this.ui.entryArea._visible=false;
        if(message!="")this.ui.message._height=y-this.ui.message._y-12;
        // Taller windows stay centred on the authored place.
        this.ui.entry._y=y;
        this.ui._x=this.place.x;this.ui._y=this.place.y-(y-this.places.Plain.entryArea.y)/2;
        this.field.maxChars=maxChars;this.field.restrict=restrict;this.field.text=String(value);
        this.ui._visible=true;this.field.focused=true;
        this.menu.bridge.textInput(true);Selection.setFocus(this.field.textField);
        Selection.setSelection(0,String(value).length);
    }
    function value(){return this.field.text;}
    function onResult(event)
    {
        if(!this.active)return;
        // Opened for a value only (no dialog, e.g. Hex ARGB in the colour picker).
        if(this.callback!=undefined){var c=this.callback;var text=this.value();this.close();if(event.nameChanged)c.scope[c.method](text);return;}
        if(event.nameChanged)this.menu.acceptDialog();else this.menu.closeDialog();
    }
    function handleInput(details,code)
    {
        if(details.value!="keyDown")return true;
        var nav=details.navEquivalent;
        // Space and Skyrim's translated E must remain characters while typing.
        if(code==13||nav==gfx.ui.NavigationCode.GAMEPAD_A||(code==undefined&&nav==gfx.ui.NavigationCode.ENTER))this.ui.entry.onAccept();
        // Skyrim sends the controller's B as Tab (its Cancel control).
        else if(code==9||code==27||nav==gfx.ui.NavigationCode.GAMEPAD_B||nav==gfx.ui.NavigationCode.TAB||nav=="escape-gamepad_B")this.ui.entry.onCancel();
        return true;
    }
    function close()
    {
        this.active=false;this.pending=undefined;this.callback=undefined;this.field.focused=false;this.ui._visible=false;this.ui._x=-2500;
        Selection.setFocus(null);this.menu.bridge.textInput(false);
    }
}
