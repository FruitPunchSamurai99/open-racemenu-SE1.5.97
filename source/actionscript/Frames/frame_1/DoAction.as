_global.gfxExtensions = true;
Stage.scaleMode = "showAll";
var OpenRaceMenu = new openracemenu.Menu(this);
function InitExtensions() { OpenRaceMenu.initExtensions(); }
function SetPlatform(platform, ps3) { OpenRaceMenu.setPlatform(platform, ps3); }
function handleInput(details, path) { return OpenRaceMenu.handleInput(details, path); }
function AddAction(action) { OpenRaceMenu.sculpt.addAction(action); }
function onUnload() { OpenRaceMenu.dispose(); }
stop();
