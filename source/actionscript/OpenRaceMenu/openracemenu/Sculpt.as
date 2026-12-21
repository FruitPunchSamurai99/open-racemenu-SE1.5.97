class openracemenu.Sculpt
{
    var menu;var bridge;var active;var brushes;var brush;var meshes;var history;var historyIndex;var limit;
    var size;var loader;var gesture;var secondaryHeld;var meshOffset;var toolSelection;var importParts;var mapping;var matchingMesh;
    var names;var cursor;var controlButton;var livePreview;var editor;var editorListener;var editorToken;var editorTimeout;var propertyDrag;
    var pointerHeld;var pointerKind;var session;var importName;
    function Sculpt(owner)
    {
        this.menu=owner;this.bridge=owner.bridge;this.active=false;this.meshes=[];this.history=[];this.historyIndex=-1;
        this.names=["Mask add","Mask subtract","Inflate","Deflate","Move","Smooth"];this.meshOffset=0;this.toolSelection=0;this.editorToken=0;
    }
    function enter()
    {
        if(this.active)return true;
        if(this.bridge.chargen.bEnableSculpting!=true){this.menu.status("Sculpting is disabled or CharGen is unavailable");return false;}
        // RaceMenu keeps the morph editor (and its undo stack) while the player
        // visits Presets or Camera; only Sliders, preset load and name entry release it.
        if(!this.session){
            this.size=this.bridge.nativeCall("CreateMorphEditor",[]);
            if(!(this.size.width>0&&this.size.height>0)){this.bridge.nativeCall("ReleaseMorphEditor",[]);this.menu.status("The sculpt renderer could not be created");return false;}
            this.history=[];this.historyIndex=-1;this.limit=this.bridge.nativeCall("GetActionLimit",[]);
            this.cursor={x:this.size.width/2,y:this.size.height/2};
            this.brushes=this.bridge.nativeCall("GetBrushes",[]);this.brush=this.bridge.nativeCall("GetCurrentBrush",[]);
            if(this.brushes.length==undefined||this.brushes.length==0){this.bridge.nativeCall("ReleaseMorphEditor",[]);this.menu.status("No sculpt brushes available");return false;}
            if(this.brush==undefined||this.brush<0||this.brush>5)this.brush=2;
            var order=[2,3,4,5,0,1];for(var i=0;i<order.length;i++)if(order[i]==this.brush)this.toolSelection=i;
            this.bridge.nativeCall("SetCurrentBrush",[this.brush]);this.meshes=this.bridge.nativeCall("GetMeshes",[]);
            if(this.meshes==undefined)this.meshes=[];
            this.session=true;
        }
        this.active=true;this.livePreview=false;
        var token=++this.editorToken;this.editorListener={owner:this,token:token};
        this.editorListener.onLoadInit=function(clip){this.owner.editorLoaded(clip,this.token);};
        this.editorListener.onLoadError=function(clip,error){this.owner.editorFailed(this.token,error);};
        this.loader=new MovieClipLoader();this.loader.addListener(this.editorListener);
        this.menu.ui.meshEditorHost._visible=true;
        this.menu.status("Loading mesh editor...");
        this.editorTimeout=setInterval(this,"editorFailed",5000,token,"Load timed out");
        if(!this.loader.loadClip("openrm/mesheditor.swf",this.menu.ui.meshEditorHost.content))this.editorFailed(token,"Invalid load target");
        return this.active;
    }
    function editorLoaded(clip,token)
    {
        if(token!=this.editorToken||!this.active||this.menu.disposed)return;
        if(typeof clip.initialize!="function"){this.editorFailed(token,"Missing initialize entry point");return;}
        clip._lockroot=true;clip._x=0;clip._y=0;clip.initialize(this.size,this);
    }
    function editorReady(view)
    {
        if(!this.active||this.menu.disposed){view.dispose();return;}
        clearInterval(this.editorTimeout);this.editorTimeout=undefined;this.editor=view;
        // Existing sculpt actions bind to the separate movie's authored panels.
        this.menu.ui.tools=view.ui.tools;this.menu.ui.parts=view.ui.parts;
        this.menu.ui.mesh=view.ui.textureHost;this.menu.ui.meshCursor=view.ui.cursor;this.menu.ui.meshHint=view.ui.hint;
        this.menu.status("");this.render();
    }
    function editorFailed(token,reason)
    {
        if(token!=this.editorToken||!this.active)return;
        this.menu.setMode(0);this.menu.status("Could not load openrm/mesheditor.swf ("+reason+")");
    }
    // Leave the Sculpt view but keep the native editor and its history.
    function hide()
    {
        if(!this.active)return;
        this.endGesture();this.secondary(false);this.releaseImport();++this.editorToken;
        clearInterval(this.editorTimeout);this.editorTimeout=undefined;
        // Drop Scaleform's texture reference before any native release.
        this.editor.dispose();this.loader.removeListener(this.editorListener);
        this.loader.unloadClip(this.menu.ui.meshEditorHost.content);this.menu.ui.meshEditorHost._visible=false;
        this.editor=undefined;this.loader=undefined;this.editorListener=undefined;
        this.active=false;
    }
    // Release the native editor too (Sliders, preset load, name entry, close).
    function leave()
    {
        this.hide();
        if(!this.session)return;
        this.bridge.nativeCall("ReleaseMorphEditor",[]);this.session=false;this.history=[];this.historyIndex=-1;
    }
    function current()
    {
        for(var i=0;i<this.brushes.length;i++)if(this.brushes[i].type==this.brush)return this.brushes[i];
        return undefined;
    }
    function render()
    {
        if(!this.active||!this.editor.ready)return;
        this.editor.render(this.livePreview,this.menu.focusPanel,this.menu.modal.kind,this.cursor);
        var tools=this.menu.ui.tools;var panel=this.menu.ui.parts;
        openracemenu.Widgets.title(tools.title,"Sculpt / "+this.names[this.brush]);
        openracemenu.Widgets.title(panel.title,"Head parts");
        var order=[2,3,4,5,0,1];var entries=[];
        for(var i=0;i<order.length;i++)entries.push({name:this.names[order[i]],action:"brush",type:order[i]});
        var b=this.current();var keys=["radius","strength","falloff"];
        var labels=["Radius","Strength","Falloff"];
        for(var j=0;j<keys.length;j++)entries.push({name:labels[j],display:openracemenu.Widgets.number(b[keys[j]]),action:"property",key:keys[j],min:b[keys[j]+"Min"],max:b[keys[j]+"Max"],step:b[keys[j]+"Interval"],value:b[keys[j]],disabled:b[keys[j]+"Min"]==b[keys[j]+"Max"]});
        entries.push({name:"Mirror",display:b.mirror?"On":"Off",action:"mirror"});
        entries.push({name:"Undo",action:"undo",disabled:this.historyIndex<0});
        entries.push({name:"Redo",action:"redo",disabled:this.historyIndex>=this.history.length-1});
        entries.push({name:"Import head",action:"import"});
        entries.push({name:"Export head",action:"export",disabled:this.bridge.chargen.bEnableHeadExport!=true});
        entries.push({name:"Clear sculpt...",action:"clear"});
        openracemenu.Widgets.list(tools,entries,0,15,this.menu.focusPanel==0?this.toolSelection:-1,this,"tool");
        for(var k=0;k<15;k++){
            var clip=tools["row"+k];
            clip.pinned=k<6&&entries[k].type==this.brush;
            if(k<6){clip.chosen=entries[k].type==this.brush;clip.gotoAndStop(clip.chosen||(this.menu.focusPanel==0&&this.toolSelection==k)?"Selected":"Default");}
        }
        for(var r=6;r<9;r++){
            var row=tools["row"+r];row.index=r;
            row.onPress=function(){
                if(this.disabled||this.owner.menu.modal!=undefined)return;
                this.owner.menu.focusPanel=0;this.owner.toolSelection=this.index;
                if(openrm.Layout.overTrack(this)){this.owner.propertyDrag={clip:this,data:this.data};this.owner.dragProperty();}
                else this.owner.render();
            };
            row.onMouseMove=function(){if(this.owner.propertyDrag.clip==this)this.owner.dragProperty();};
            row.onRelease=row.onReleaseOutside=function(){this.owner.propertyDrag=undefined;};
        }
        var parts=[];
        for(var m=0;m<this.meshes.length;m++)parts.push({name:this.meshes[m].name,display:(this.meshes[m].visible?"Show ":"Hide ")+(this.meshes[m].locked?"Lock":"Edit"),mesh:this.meshes[m],action:"mesh"});
        var page=parts.slice(this.meshOffset,this.meshOffset+10);
        page.push({name:"All head parts",display:this.meshes.length,action:"all"});
        page.push({name:"History",display:(this.historyIndex+1)+" / "+this.history.length,action:"history"});
        page.push({name:"Show all parts",action:"show"});page.push({name:"Wireframe on / off",action:"wire"});
        page.push({name:"Live preview",display:this.livePreview?"On":"Off",action:"preview"});
        openracemenu.Widgets.list(panel,page,0,15,this.menu.focusPanel==1?this.menu.detailOffset:-1,this,"partAction");
        // The first ten rows scroll through the head parts; the action rows below stay put.
        panel.owner=this;panel.onScrollTo=function(offset){this.owner.meshOffset=offset;this.owner.render();};
        openrm.ScrollBar.update(panel.scrollbar,this.meshOffset,10,this.meshes.length);
    }
    // Keys act on the row under the mouse, unless they belong to the other panel or the mesh.
    function hoverRow(clip,index)
    {
        if(this.gesture!=undefined||this.propertyDrag!=undefined)return false;
        if(clip.handler=="tool"){if(this.menu.focusPanel!=0)return false;this.toolSelection=index;return true;}
        if(clip.handler=="partAction"){if(this.menu.focusPanel!=1)return false;this.menu.detailOffset=index;return true;}
        return false;
    }
    function tool(d)
    {
        this.menu.focusPanel=0;for(var i=0;i<15;i++)if(this.menu.ui.tools["row"+i].data==d)this.toolSelection=i;
        if(d.action=="brush"){this.endGesture();this.brush=d.type;this.bridge.nativeCall("SetCurrentBrush",[this.brush]);this.render();}
        else if(d.action=="property")this.render();
        else if(d.action=="mirror"){var b=this.current();b.mirror=b.mirror?0:1;this.sendBrush(b);}
        else if(d.action=="undo")this.undo();else if(d.action=="redo")this.redo();
        else if(d.action=="import")this.importHead();else if(d.action=="export")this.exportHead();else if(d.action=="clear")this.clearSculpt();
    }
    function setProperty(value,key){var b=this.current();b[key]=value;this.sendBrush(b);}
    function dragProperty()
    {
        if(this.propertyDrag==undefined||this.menu.modal!=undefined)return;
        var d=this.propertyDrag.data;var fraction=openrm.Layout.dragged(this.propertyDrag.clip);
        this.setProperty(openracemenu.Model.quantize(d,d.min+(d.max-d.min)*fraction),d.key);
    }
    function adjustProperty(direction)
    {
        if(!this.active||this.menu.modal!=undefined||this.menu.focusPanel!=0||this.toolSelection<6||this.toolSelection>8)return;
        var d=this.menu.ui.tools["row"+this.toolSelection].data;if(d.disabled)return;
        this.setProperty(openracemenu.Model.quantize(d,d.value+direction*d.step),d.key);
    }
    function sendBrush(b){this.bridge.nativeCall("SetBrushData",[b.type,{radius:b.radius,strength:b.strength,falloff:b.falloff,mirror:b.mirror?1:0}]);this.render();}
    // Sprint held = secondary; the right mouse button then pans instead of rotating.
    function secondary(down)
    {
        if(!this.active||this.secondaryHeld==down)return;
        this.secondaryHeld=down;this.render();this.menu.bottomHints();
    }
    // BrushCategoryList: Up / Down select the previous / next brush, wrapping.
    function cycleBrush(delta)
    {
        if(!this.active)return;this.endGesture();
        var count=this.brushes.length>0?this.brushes.length:6;
        this.brush=(this.brush+delta+count)%count;this.bridge.nativeCall("SetCurrentBrush",[this.brush]);this.render();
    }
    // Clear sculpt: CharGen.ClearSculptData on every unlocked mesh.
    function clearUnlocked()
    {
        if(!this.active)return;var indices=[];
        for(var i=0;i<this.meshes.length;i++)if(!this.meshes[i].locked)indices.push(this.meshes[i].meshIndex);
        this.performClear(indices);this.menu.status("Sculpt cleared on "+indices.length+" unlocked parts");
    }
    function point()
    {
        return this.editor.point();
    }
    function inside(p){return p.x>=0&&p.y>=0&&p.x<this.size.width&&p.y<this.size.height;}
    function beginGesture(aux)
    {
        if(!this.active||!this.editor.imageReady||this.livePreview||this.menu.modal!=undefined)return;var p=this.point();if(!this.inside(p))return;
        this.endGesture();Selection.setFocus(null);this.bridge.textInput(false);
        if(this.menu.focusPanel==2){this.menu.focusPanel=0;this.render();}
        // Right button: rotate, or pan while Sprint is held (RaceMenu). Left button
        // paints; Space / Shift + left button remain rotate / pan shortcuts.
        this.pointerHeld=true;this.pointerKind=aux?(this.secondaryHeld?"Pan":"Rotate"):Key.isDown(32)?"Rotate":Key.isDown(16)?"Pan":"Paint";
        this.startGesture(this.pointerKind,p);
    }
    function startGesture(kind,p)
    {
        var hit=this.bridge.nativeCall("Begin"+kind+"Mesh",[p.x,p.y]);
        if(kind=="Paint"&&!hit){
            // A failed pick can still have started native per-mesh stroke state.
            this.bridge.nativeCall("EndPaintMesh",[]);
            this.menu.status("No surface under brush - drag onto the mesh or check Head parts");return false;
        }
        this.gesture=kind;this.menu.status("");return true;
    }
    function moveGesture()
    {
        if(!this.active||!this.editor.imageReady||this.livePreview||this.menu.modal!=undefined)return;var p=this.point();
        if(this.gesture!=undefined){
            if(this.gesture=="Paint"&&!this.inside(p))return;
            if(this.gesture=="Paint")this.bridge.nativeCall("DoHoverMesh",[p.x,p.y]);
            this.bridge.nativeCall("Do"+this.gesture+"Mesh",[p.x,p.y]);
        }else if(this.inside(p)){
            this.bridge.nativeCall("DoHoverMesh",[p.x,p.y]);
            if(this.pointerHeld&&this.pointerKind=="Paint")this.startGesture("Paint",p);
        }
    }
    function endGesture(){if(this.gesture!=undefined)this.bridge.nativeCall("End"+this.gesture+"Mesh",[]);this.gesture=undefined;this.controlButton=undefined;this.propertyDrag=undefined;this.pointerHeld=false;this.pointerKind=undefined;}
    function updateCursor()
    {
        this.editor.updateCursor(this.cursor);
    }
    function controller(nav,value)
    {
        if(!this.active||!this.editor.imageReady||this.livePreview||this.menu.modal!=undefined)return;
        if(nav=="gamepad_L3"){if(value=="keyDown")this.secondary(true);else if(value=="keyUp")this.secondary(false);return;}
        if(value=="keyUp"){if(nav==this.controlButton)this.endGesture();return;}
        if(value!="keyDown"&&value!="keyHold")return;
        if(nav=="left"||nav=="right"||nav=="up"||nav=="down") {
            var step=this.size.width/128;
            this.cursor.x=Math.max(0,Math.min(this.size.width-1,this.cursor.x+(nav=="left"?-step:nav=="right"?step:0)));
            this.cursor.y=Math.max(0,Math.min(this.size.height-1,this.cursor.y+(nav=="up"?-step:nav=="down"?step:0)));
            this.bridge.nativeCall(this.gesture==undefined?"DoHoverMesh":"Do"+this.gesture+"Mesh",[this.cursor.x,this.cursor.y]);this.updateCursor();
        }else if((nav=="gamepad_A"||nav=="enter"||nav=="gamepad_X"||nav=="gamepad_Y")&&value=="keyDown") {
            this.endGesture();var kind=nav=="gamepad_X"?"Rotate":nav=="gamepad_Y"?"Pan":"Paint";
            if(this.startGesture(kind,this.cursor))this.controlButton=nav;
        }
    }
    // Controller mesh zoom: LB out, RB in (LT / RT are fixed to the mode switch).
    function zoomMesh(dir)
    {
        if(!this.active||!this.editor.imageReady||this.livePreview||this.menu.modal!=undefined)return;
        var r=this.bridge.nativeCall("GetMeshCameraRadius",[]);this.bridge.nativeCall("SetMeshCameraRadius",[Math.max(1,Math.min(200,r-dir*1.5))]);
    }
    function wheel(delta)
    {
        var p=this.point();if(this.editor.imageReady&&this.inside(p)&&!this.livePreview){var r=this.bridge.nativeCall("GetMeshCameraRadius",[]);this.bridge.nativeCall("SetMeshCameraRadius",[Math.max(1,Math.min(200,r-delta*1.5))]);}
        else if(this.menu.ui.parts._visible&&openrm.Layout.over(this.menu.ui,this.menu.ui.parts,0)){this.meshOffset=Math.max(0,Math.min(this.meshOffset-delta,Math.max(0,this.meshes.length-10)));this.render();}
    }
    function setMesh(mesh)
    {
        this.bridge.nativeCall("SetMeshData",[mesh.meshIndex,{wireframe:mesh.wireframe,locked:mesh.locked,visible:mesh.visible,wfColor:mesh.wfColor}]);this.render();
    }
    function partAction(d)
    {
        if(this.menu.focusPanel!=2&&d.action!="preview")this.menu.focusPanel=1;
        for(var i=0;i<15;i++)if(this.menu.ui.parts["row"+i].data==d)this.menu.detailOffset=i;
        if(d.action=="mesh")this.editMesh(d.mesh);
        else if(d.action=="preview"){this.endGesture();this.secondary(false);this.livePreview=!this.livePreview;this.render();}
        else if(d.action=="history")this.showHistory();
        else if(d.action=="all"){var rows=[];for(var i=0;i<this.meshes.length;i++)rows.push({name:this.meshes[i].name,display:this.meshes[i].vertices,mesh:this.meshes[i],action:"mesh"});this.menu.showList("Head parts",rows,this,"partAction","");}
        else if(d.action=="show"){for(var j=0;j<this.meshes.length;j++){this.meshes[j].visible=true;this.setMesh(this.meshes[j]);}}
        else if(d.action=="wire"){var enabled=false;for(var k=0;k<this.meshes.length;k++)if(!this.meshes[k].wireframe)enabled=true;for(var n=0;n<this.meshes.length;n++){this.meshes[n].wireframe=enabled;this.setMesh(this.meshes[n]);}}
    }
    function editMesh(mesh)
    {
        var rows=[{name:"Visible",display:mesh.visible?"On":"Off",property:"visible",mesh:mesh},
            {name:"Editable",display:mesh.locked?"Locked":"Unlocked",property:"locked",mesh:mesh,disabled:!mesh.morphable},
            {name:"Wireframe",display:mesh.wireframe?"On":"Off",property:"wireframe",mesh:mesh},
            {name:"Wire color",display:this.menu.colors.hex(mesh.wfColor),property:"color",mesh:mesh}];
        this.menu.showList(mesh.name,rows,this,"meshProperty",mesh.vertices+" vertices   /   "+(mesh.morphable?"Morphable":"Read-only geometry"));
    }
    function meshProperty(d)
    {
        if(d.property=="color")this.menu.colors.picker(d.mesh.wfColor,this,"meshColor",d.mesh,"previewMeshColor");
        else {d.mesh[d.property]=!d.mesh[d.property];this.setMesh(d.mesh);this.editMesh(d.mesh);}
    }
    function previewMeshColor(color,mesh){mesh.wfColor=color;this.setMesh(mesh);}
    function meshColor(color,mesh){this.previewMeshColor(color,mesh);this.editMesh(mesh);}
    function addAction(action)
    {
        if(!this.active)return;
        if(this.historyIndex<this.history.length-1)this.history.splice(this.historyIndex+1);
        if(this.history.length>=this.limit)this.history.shift();
        this.history.push(action);this.historyIndex=action.id;
        for(var i=0;i<this.history.length;i++)this.history[i].historyIndex=i;
        this.render();
    }
    // GoToAction updates the face model (UpdateModelFace); UndoAction/RedoAction do not.
    function undo(){this.endGesture();if(this.historyIndex>=0)this.historyIndex=this.bridge.nativeCall("GoToAction",[this.historyIndex-1]);this.render();}
    function redo(){this.endGesture();if(this.historyIndex<this.history.length-1)this.historyIndex=this.bridge.nativeCall("GoToAction",[this.historyIndex+1]);this.render();}
    // HistoryWindow.createActionName: undo types 1 stroke, 2 clear mask, 3 clear
    // sculpt, 4 import; stroke types are 1-based (1 Mask add ... 6 Smooth).
    function actionName(a)
    {
        var suffix=(a.vertices>0?" ("+a.vertices+")":"")+(a.mirror==true?" (mirror)":"");
        var name=a.type==1?(a.stroke>=1&&a.stroke<=6?this.names[a.stroke-1]:"Unknown stroke"):a.type==2?"Clear mask":a.type==3?"Clear sculpt":a.type==4?"Import geometry":"Unknown action";
        return name+suffix;
    }
    function showHistory()
    {
        var rows=[{name:"Opening state",historyIndex:-1}];
        for(var i=0;i<this.history.length;i++){var a=this.history[i];rows.push({name:(i+1)+". "+this.actionName(a)+" / "+a.part,display:i<=this.historyIndex?"Applied":"Undone",historyIndex:i});}
        this.menu.showList("History",rows,this,"goTo","Select a state to undo or redo up to that point");
    }
    function goTo(d){this.endGesture();this.historyIndex=this.bridge.nativeCall("GoToAction",[d.historyIndex]);this.menu.closeDialog();this.render();}
    function clearSculpt()
    {
        var rows=[];var indices=[];
        for(var i=0;i<this.meshes.length;i++)if(this.meshes[i].morphable){
            indices.push(this.meshes[i].meshIndex);
            rows.push({name:this.meshes[i].name,mesh:this.meshes[i],display:"Select"});
        }
        rows.unshift({name:"Clear all",display:indices.length+" parts",indices:indices,disabled:indices.length==0});
        this.menu.showList("Clear sculpt / choose part",rows,this,"confirmClear","Choose one part or clear sculpt on all head parts.");
    }
    function confirmClear(d)
    {
        if(d.indices!=undefined){
            if(d.indices.length==0)return;
            this.menu.confirm("Clear all sculpt?","Reset sculpt on all "+d.indices.length+" head parts, including hidden or locked parts. Undo works per part.",this,"performClear",d.indices);
        }else this.menu.confirm("Clear sculpt?",d.mesh.name+" will return to its unsculpted geometry.",this,"performClear",[d.mesh.meshIndex]);
    }
    function performClear(indices){this.endGesture();if(indices.length>0)this.bridge.nativeCall("ClearSculptData",[indices]);}
    function exportHead(){this.menu.inputDialog("Export head",this.menu.model.playerName,this,"exportNamed");}
    function exportNamed(name)
    {
        if(!this.menu.presets.validName(name)){this.menu.status("Use a filename without path separators");return;}
        var existing=this.bridge.nativeCall("GetExternalFiles",["Data/SKSE/Plugins/CharGen",["*.nif","*.dds"]]);
        for(var i=0;i<existing.length;i++)if(existing[i].name.toLowerCase()==name.toLowerCase()+".nif"||existing[i].name.toLowerCase()==name.toLowerCase()+".dds"){this.menu.confirm("Overwrite head export?",name+" already exists.",this,"performExport",name);return;}
        this.performExport(name);
    }
    function performExport(name){this.bridge.nativeCall("ExportHead",["Data/SKSE/Plugins/CharGen/"+name]);this.menu.status("Head export requested: "+name+".nif + .dds");}
    function importHead(){this.menu.presets.chooseFile("Import head","Data/SKSE/Plugins/CharGen",["*.nif"],this,"readHead");}
    function readHead(file)
    {
        this.endGesture();var path=file.path.split("\\").join("/");if(path.substr(0,5).toLowerCase()=="data/")path=path.substr(5);
        this.importParts=this.bridge.nativeCall("ImportHead",[path]);
        if(!(this.importParts instanceof Array)||this.importParts.length==0){this.menu.status("No compatible head geometry found");this.releaseImport();return;}
        // RaceMenu ImportDialog matches by vertex count. Prefer an equally named
        // part first, then any unused part with the same vertex count.
        this.mapping=[];var used={};
        for(var i=0;i<this.meshes.length;i++){
            this.mapping[i]=-1;if(!this.meshes[i].morphable)continue;
            for(var j=0;j<this.importParts.length;j++)if(!used[j]&&this.meshes[i].name==this.importParts[j].name&&this.meshes[i].vertices==this.importParts[j].vertices){this.mapping[i]=this.importParts[j].gIndex;used[j]=true;break;}
        }
        for(var k=0;k<this.meshes.length;k++){
            if(this.mapping[k]>=0||!this.meshes[k].morphable)continue;
            for(var n=0;n<this.importParts.length;n++)if(!used[n]&&this.meshes[k].vertices==this.importParts[n].vertices){this.mapping[k]=this.importParts[n].gIndex;used[n]=true;break;}
        }
        this.importName=file.name;
        this.showMapping();
    }
    function showMapping()
    {
        var rows=[];for(var i=0;i<this.meshes.length;i++)rows.push({name:this.meshes[i].name,display:this.mapping[i]<0?"Skip":"Matched",meshIndex:i,disabled:!this.meshes[i].morphable});
        rows.push({name:"Apply selected parts",apply:true});
        this.menu.showList("Match imported geometry",rows,this,"chooseMapping","Only equal vertex counts can be matched. Masked vertices are preserved.");
        this.menu.modal.cancelScope=this;this.menu.modal.cancelMethod="releaseImport";
    }
    function chooseMapping(d)
    {
        if(d.apply){var any=false;for(var i=0;i<this.mapping.length;i++)if(this.mapping[i]>=0)any=true;if(!any){this.menu.status("Match at least one compatible part");return;}
            this.menu.modal.cancelScope=undefined;this.menu.closeDialog();this.bridge.nativeCall("LoadImportedHead",[this.mapping]);this.releaseImport();this.menu.status("Imported data from "+this.importName);return;}
        this.matchingMesh=d.meshIndex;var mesh=this.meshes[this.matchingMesh];var rows=[{name:"Skip this part",gIndex:-1}];
        for(var j=0;j<this.importParts.length;j++)rows.push({name:this.importParts[j].name,display:this.importParts[j].vertices+" vertices",gIndex:this.importParts[j].gIndex,disabled:this.importParts[j].vertices!=mesh.vertices});
        this.menu.showList(mesh.name,rows,this,"setMapping",mesh.vertices+" vertices required");
        this.menu.modal.cancelScope=this;this.menu.modal.cancelMethod="releaseImport";
    }
    function setMapping(d){this.mapping[this.matchingMesh]=d.gIndex;this.showMapping();}
    function releaseImport(){this.bridge.nativeCall("ReleaseImportedHead",[]);this.importParts=undefined;this.mapping=undefined;}
    function navigate(delta){this.toolSelection=Math.max(0,Math.min(14,this.toolSelection+delta));this.render();}
    function activate(){this.menu.ui.tools["row"+this.toolSelection].onRelease();}
}
