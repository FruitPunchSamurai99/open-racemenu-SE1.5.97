var Details = new openrm.Details(this);
function initialize(options, owner) { Details.initialize(options, owner); }
function onUnload() { Details.dispose(); }
stop();
