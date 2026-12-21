var PresetBrowser = new openrm.PresetBrowser(this);
function initialize(options, owner) { PresetBrowser.initialize(options, owner); }
var PresetIndex;
function startIndex(owner) { stopIndex(); PresetIndex = new openrm.PresetIndex(owner); PresetIndex.start(); }
function stopIndex() { if(PresetIndex != undefined) PresetIndex.stop(); PresetIndex = undefined; }
function onUnload() { stopIndex(); PresetBrowser.dispose(); }
stop();
