_global.gfxExtensions = true;
Stage.scaleMode = "showAll";
var OpenRaceMenu = new openracemenu.Menu(this);
// Skyrim stretches the menu to the screen (exactFit) and widescreen mods crop it (noBorder);
// both are set after frame 1 has run and before this call.
function InitExtensions() { Stage.scaleMode = "showAll"; OpenRaceMenu.initExtensions(); }
function SetPlatform(platform, ps3) { OpenRaceMenu.setPlatform(platform, ps3); }
function handleInput(details, path) { return OpenRaceMenu.handleInput(details, path); }
function AddAction(action) { OpenRaceMenu.sculpt.addAction(action); }
function onUnload() { OpenRaceMenu.dispose(); }
stop();
