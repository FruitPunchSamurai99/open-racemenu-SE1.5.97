var ColorPicker = new openrm.ColorPicker(this);
function initialize(options, owner) { ColorPicker.initialize(options, owner); }
function onUnload() { ColorPicker.dispose(); }
stop();
