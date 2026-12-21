var MeshEditor = new openrm.MeshEditor(this);
function initialize(dimensions, owner) { MeshEditor.initialize(dimensions, owner); }
function onUnload() { MeshEditor.dispose(); }
stop();
