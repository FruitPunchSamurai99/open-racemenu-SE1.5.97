// Bounded, read-only directory traversal using the host's SKEE file API.
// No native preset loading or filesystem writes belong in the indexer.
class openrm.PresetIndex
{
    var owner;var base;var queue;var entries;var visited;var timer;var generation;
    function PresetIndex(host){this.owner=host;this.base="Data/SKSE/Plugins/CharGen/Presets";this.generation=0;}
    function normalize(path)
    {
        if(typeof path!="string")return undefined;
        var parts=path.split("\\").join("/").split("/");var out=[];
        for(var i=0;i<parts.length;i++){if(parts[i]==".."||parts[i].indexOf(":")>=0)return undefined;if(parts[i]!=""&&parts[i]!=".")out.push(parts[i]);}
        return out.join("/");
    }
    function start()
    {
        this.stop();this.queue=[{path:this.base,parent:"",depth:-1}];this.entries=[];this.visited={};this.visited[this.base.toLowerCase()]=true;
        this.timer=setInterval(this,"tick",16);this.owner.onPresetIndex(this.entries,true,"");this.tick();
    }
    function stop(){++this.generation;clearInterval(this.timer);this.timer=undefined;this.queue=[];}
    function tick()
    {
        var token=this.generation;var budget=4;
        while(this.queue.length&&budget-->0){
            var folder=this.queue.shift();var items=this.owner.readPresetFolder(folder.path);
            if(token!=this.generation)return;
            for(var i=0;i<items.length;i++){
                var item=items[i];var path=this.normalize(item.path);
                if(path==undefined||path.toLowerCase().indexOf(this.base.toLowerCase()+"/")!=0)continue;
                if(path.substring(0,path.lastIndexOf("/")).toLowerCase()!=folder.path.toLowerCase())continue;
                var key=path.toLowerCase();if(this.visited[key])continue;
                var name=path.substr(path.lastIndexOf("/")+1);var ext=name.substr(name.lastIndexOf(".")).toLowerCase();
                if(!item.directory&&ext!=".jslot"&&ext!=".slot")continue;
                this.visited[key]=true;
                var entry={path:path,name:name,parent:folder.depth<0?"":folder.path,depth:folder.depth+1,directory:item.directory==true,relative:path.substr(this.base.length+1),size:item.size,modified:item.lastModified instanceof Date?item.lastModified.getTime():undefined};
                this.entries.push(entry);
                if(entry.directory&&entry.depth<32)this.queue.push(entry);
            }
        }
        this.entries.sortOn("relative",Array.CASEINSENSITIVE);
        var running=this.queue.length>0;this.owner.onPresetIndex(this.entries,running,"");
        if(!running){clearInterval(this.timer);this.timer=undefined;}
    }
}
