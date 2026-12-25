_global.gfxExtensions = true;
Stage.scaleMode = "showAll";
var OpenRaceMenu = new openracemenu.Menu(this);
function InitExtensions()
{
   Stage.scaleMode = "showAll";
   OpenRaceMenu.initExtensions();
   gfx.io.GameDelegate.addCallBack("AddAction", _root, "ORMAddAction");
}
function SetPlatform(platform, ps3)
{
   OpenRaceMenu.setPlatform(platform,ps3);
}
function handleInput(details, path)
{
   return OpenRaceMenu.handleInput(details,path);
}
function AddAction(action)
{
   OpenRaceMenu.sculpt.addAction(action);
}
function ORMAddAction(action)
{
   var ormS = OpenRaceMenu.sculpt;
   if(ormS.historyIndex < ormS.history.length - 1)
   {
      ormS.history.splice(ormS.historyIndex + 1);
   }
   if(ormS.history.length >= ormS.limit)
   {
      ormS.history.shift();
   }
   action.id = ormS.history.length;
   ormS.addAction(action);
}
function onUnload()
{
   OpenRaceMenu.dispose();
}
stop();
