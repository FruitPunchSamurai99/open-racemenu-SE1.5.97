class openracemenu.compat.Skee
{
   var bridge;
   function Skee(bridge)
   {
      this.bridge = bridge;
   }
   function available(name)
   {
      return typeof this.bridge.chargen[name] == "function";
   }
   function nativeCall(name, args)
   {
      var _loc4_ = this.bridge.chargen;
      if(typeof _loc4_[name] != "function")
      {
         return undefined;
      }
      return _loc4_[name].apply(_loc4_,args);
   }
   function dye(name, args)
   {
      var _loc4_ = this.bridge.nioverride;
      if(typeof _loc4_[name] != "function")
      {
         return undefined;
      }
      return _loc4_[name].apply(_loc4_,args);
   }
   function modName(formId)
   {
      if(formId == undefined || !this.available("GetModName"))
      {
         return "";
      }
      var _loc3_ = this.nativeCall("GetModName",[formId]);
      return _loc3_ == undefined ? "" : _loc3_;
   }
   function partData(s)
   {
      if(this.available("GetSliderPartData"))
      {
         return this.nativeCall("GetSliderPartData",[s.id]);
      }
      var _loc3_ = [];
      var _loc4_ = s.max == undefined ? 0 : Math.floor(s.max);
      _loc4_ = Math.min(_loc4_,2048);
      var _loc5_ = 0;
      var _loc6_;
      while(_loc5_ <= _loc4_)
      {
         _loc6_ = this.nativeCall("GetSliderData",[s.id,_loc5_]);
         if(!(_loc6_ == undefined || _loc6_.formId == undefined))
         {
            _loc3_.push({name:(_loc6_.partName == undefined ? _loc6_.name : _loc6_.partName),index:_loc5_,formId:_loc6_.formId,source:this.modName(_loc6_.formId)});
         }
         _loc5_ = _loc5_ + 1;
      }
      return {parts:_loc3_,tags:[]};
   }
   function canBrowseParts(s, info)
   {
      if(s.addon || s.step == undefined)
      {
         return false;
      }
      if(this.available("GetSliderPartData"))
      {
         return info.parts > 0;
      }
      return info != undefined && info.partName != undefined;
   }
}
