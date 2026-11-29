package amf
{
   import Managers.StatManager;
   import Storage.Character;
   import Storage.Library;
   import Storage.MissionLibrary;
   import Storage.SkillLibrary;
   import flash.net.SharedObject;
   import flash.net.SharedObjectFlushStatus;
   import flash.utils.setTimeout;

   public class amfConnect
   {
      private static var saveFile:SharedObject;
      private static var activeBattle:Object;
      private static var nextBattle:uint;

      public function amfConnect()
      {
         super();
      }

      public function service(target:String, args:Array, result:Function, retry:Boolean = false, fault:Function = null) : void
      {
         setTimeout(this.dispatch,1,target,args,result);
      }

      private function dispatch(target:String, args:Array, result:Function) : void
      {
         var response:*;
         try
         {
            response = this.invoke(target,args);
         }
         catch(error:Error)
         {
            trace("Offline operation " + target + ": " + error.message);
            response = target == "BattleSystem.startMission" ? "" : this.failure(error.message);
         }
         if(result != null)
         {
            result(response);
         }
         if(target == "BattleSystem.finishMission" && response.status == 1)
         {
            Character.atrrib_free = response.freePoints;
         }
      }

      private function invoke(target:String, args:Array) : *
      {
         switch(target)
         {
            case "Analytics.libraries":
               return null;
            case "SystemLogin.getAllCharacters":
               return this.listCharacters();
            case "SystemLogin.getCharacterData":
               return this.characterData(int(args[0]));
            case "CharacterService.getInfo":
               return this.characterData(int(args[2]));
            case "CharacterService.characterRegister":
               return this.createCharacter(args[0]);
            case "CharacterService.deleteCharacter":
               return this.deleteCharacter(int(args[0]));
            case "CharacterService.getMissionRoomData":
               return {"status":1,"recruit":[],"daily":{}};
            case "CharacterService.removeRecruitments":
               return {"status":1,"result":"No recruits are active."};
            case "BattleSystem.startMission":
               return this.startMission(int(args[0]),String(args[1]));
            case "BattleSystem.finishMission":
               return this.finishMission(int(args[0]),String(args[1]),String(args[2]));
            case "CharacterService.setPoints":
               return this.setPoints(args);
            case "CharacterService.getSkillSets":
               return {"status":1,"skillsets":[]};
            case "CharacterService.getGearPresets":
               return {"status":1,"presets":[]};
            case "CharacterService.equipSkillSet":
               return this.equipSkills(int(args[0]),String(args[2]));
            case "CharacterService.buySkill":
               return this.buySkill(int(args[1]),String(args[2]));
            case "CharacterService.buyItem":
               return this.tradeItem(int(args[0]),String(args[2]),int(args[3]),true);
            case "CharacterService.sellItem":
               return this.tradeItem(int(args[0]),String(args[2]),int(args[3]),false);
            case "CharacterService.equipSet":
               return this.equipGear(args);
            case "PetService.executeService":
               if(args[0] == "getPets")
               {
                  return {"status":1,"data":[],"pets":[]};
               }
         }
         return this.failure("This feature is unavailable offline.");
      }

      private function failure(message:String) : Object
      {
         return {"status":0,"error":message,"result":message};
      }

      private function readSave() : Object
      {
         if(saveFile == null)
         {
            saveFile = SharedObject.getLocal("ninja_sage_offline_v1");
         }
         if(!saveFile.data.hasOwnProperty("profile"))
         {
            return {"nextId":1,"characters":[]};
         }
         var profile:Object = JSON.parse(String(saveFile.data.profile));
         if(!(profile.characters is Array) || int(profile.nextId) < 1)
         {
            throw new Error("The local profile could not be read.");
         }
         return profile;
      }

      private function writeSave(profile:Object) : void
      {
         var previous:* = saveFile.data.profile;
         saveFile.data.profile = JSON.stringify(profile);
         try
         {
            if(saveFile.flush() != SharedObjectFlushStatus.FLUSHED)
            {
               throw new Error("The local profile could not be saved.");
            }
         }
         catch(error:Error)
         {
            if(previous === undefined)
            {
               delete saveFile.data.profile;
            }
            else
            {
               saveFile.data.profile = previous;
            }
            throw error;
         }
      }

      private function findCharacter(profile:Object, id:int) : Object
      {
         for each(var entry:Object in profile.characters)
         {
            if(int(entry.summary.char_id) == id)
            {
               return entry;
            }
         }
         throw new Error("Local character not found.");
      }

      private function listCharacters() : Object
      {
         var rows:Array = [];
         for each(var entry:Object in this.readSave().characters)
         {
            rows.push(entry.summary);
         }
         return {"status":1,"total_characters":rows.length,"account_type":1,"tokens":0,"emblem_duration":-1,"account_data":rows};
      }

      private function createCharacter(args:Array) : Object
      {
         var profile:Object = this.readSave();
         var name:String = String(args[2]).replace(/^\s+|\s+$/g,"");
         if(name.length < 2 || profile.characters.length >= 6)
         {
            return this.failure("Choose a name of at least two characters and an empty slot.");
         }
         for each(var entry:Object in profile.characters)
         {
            if(String(entry.summary.character_name).toLowerCase() == name.toLowerCase())
            {
               return this.failure("That name is already in use.");
            }
         }
         var gender:int = int(args[3]);
         var element:int = int(args[4]);
         var starter:Array = ["","skill_13","skill_10","skill_01","skill_12","skill_09"];
         if(gender < 0 || gender > 1 || element < 1 || element > 5)
         {
            return this.failure("Choose a character and an element.");
         }
         var id:int = int(profile.nextId);
         var hair:String = "hair_" + ("0" + int(args[6])).slice(-2) + "_" + gender;
         var clothing:String = "set_01_" + gender;
         var summary:Object = {
            "char_id":id,"character_name":name,"character_level":1,"character_xp":0,
            "character_gender":gender,"character_rank":1,"character_element_1":element,
            "character_element_2":0,"character_element_3":0,"character_talent_1":0,
            "character_talent_2":0,"character_talent_3":0,"character_gold":1000,
            "character_tp":0,"character_prestige":0
         };
         var gear:Object = {
            "weapon":"wpn_01","back_item":"back_01","accessory":"accessory_01",
            "clothing":clothing,"hairstyle":hair,"face":"face_01_" + gender,
            "skills":starter[element],"senjutsu_skills":"","hair_color":String(args[5]),
            "skin_color":"null|null","anims":{}
         };
         var inventory:Object = {
            "char_weapons":"wpn_01:1","char_back_items":"back_01:1",
            "char_accessories":"accessory_01:1","char_sets":clothing + ":1",
            "char_hairs":hair,"char_skills":starter[element],"char_talent_skills":"",
            "char_senjutsu_skills":"","char_materials":"","char_items":"",
            "char_essentials":"","char_animations":""
         };
         var points:Object = {"atrrib_wind":0,"atrrib_fire":0,"atrrib_lightning":0,"atrrib_water":0,"atrrib_earth":0,"atrrib_free":1};
         profile.nextId = id + 1;
         profile.characters.push({"summary":summary,"gear":gear,"inventory":inventory,"points":points,"ss":0});
         this.writeSave(profile);
         return {"status":1};
      }

      private function deleteCharacter(id:int) : Object
      {
         var profile:Object = this.readSave();
         var character:Object = this.findCharacter(profile,id);
         profile.characters.splice(profile.characters.indexOf(character),1);
         this.writeSave(profile);
         return {"status":1};
      }

      private function characterData(id:int) : Object
      {
         var entry:Object = this.findCharacter(this.readSave(),id);
         var detail:Object = entry.summary;
         detail.character_id = id;
         detail.character_class = 0;
         detail.character_senjutsu = 0;
         detail.character_ss = entry.ss;
         detail.character_merit = 0;
         detail.character_pvp_points = 0;
         return {
            "status":1,"character_data":detail,"character_sets":entry.gear,
            "character_inventory":entry.inventory,"character_points":entry.points,
            "character_slots":{"weapons":100,"back_items":100,"accessories":100,"hairstyles":100,"clothing":100},
            "pet_data":{},"pet_count":0,"events":{"welcome_bonus":1},"has_unread_mails":false,
            "recruiters":[],"recruit_data":[],"features":[],"clan":null
         };
      }

      private function startMission(id:int, missionId:String) : String
      {
         var entry:Object = this.findCharacter(this.readSave(),id);
         var mission:Object = MissionLibrary.getMissionInfo(missionId);
         if(mission.msn_id != missionId || mission.msn_enemy.length == 0 || int(mission.msn_level) > int(entry.summary.character_level))
         {
            return "";
         }
         var code:String = ("0000000000" + (++nextBattle)).slice(-10);
         activeBattle = {"id":id,"missionId":missionId,"code":code,"rewards":mission.msn_rewards};
         return code;
      }

      private function finishMission(id:int, missionId:String, code:String) : Object
      {
         if(activeBattle == null || activeBattle.code != code || activeBattle.id != id || activeBattle.missionId != missionId)
         {
            return this.failure("The local battle is no longer active.");
         }
         var profile:Object = this.readSave();
         var entry:Object = this.findCharacter(profile,id);
         var summary:Object = entry.summary;
         var rewards:Object = activeBattle.rewards;
         var oldLevel:int = int(summary.character_level);
         var level:int = oldLevel;
         var xp:int = int(summary.character_xp) + int(rewards.xp);
         var stats:StatManager = new StatManager();
         while(level < 85 && xp >= int(stats.calculate_xp(level)))
         {
            level++;
         }
         summary.character_xp = xp;
         summary.character_level = level;
         summary.character_gold = int(summary.character_gold) + int(rewards.gold);
         summary.character_tp = int(summary.character_tp) + int(rewards.tp);
         entry.ss = int(entry.ss) + int(rewards.ss);
         entry.points.atrrib_free = int(entry.points.atrrib_free) + level - oldLevel;
         this.writeSave(profile);
         activeBattle = null;
         var bonuses:Array = [];
         if(int(rewards.tp) > 0)
         {
            bonuses.push("tp_" + rewards.tp);
         }
         if(int(rewards.ss) > 0)
         {
            bonuses.push("ss_" + rewards.ss);
         }
         return {
            "status":1,"result":[int(rewards.xp),int(rewards.gold),bonuses],
            "level":level,"xp":xp,"level_up":level > oldLevel,"account_tokens":0,
            "freePoints":entry.points.atrrib_free
         };
      }

      private function setPoints(args:Array) : Object
      {
         var profile:Object = this.readSave();
         var entry:Object = this.findCharacter(profile,int(args[0]));
         var keys:Array = ["atrrib_wind","atrrib_fire","atrrib_lightning","atrrib_water","atrrib_earth","atrrib_free"];
         var total:int = 0;
         var previous:int = 0;
         for(var index:int = 0; index < keys.length; index++)
         {
            var value:Number = Number(args[index + 2]);
            if(!isFinite(value) || value < 0 || value != int(value))
            {
               return this.failure("Invalid attribute points.");
            }
            total += int(value);
            previous += int(entry.points[keys[index]]);
            entry.points[keys[index]] = int(value);
         }
         if(total != previous)
         {
            return this.failure("Invalid attribute point total.");
         }
         this.writeSave(profile);
         return {"status":1};
      }

      private function equipSkills(id:int, skills:String) : Object
      {
         var profile:Object = this.readSave();
         var entry:Object = this.findCharacter(profile,id);
         var owned:Array = String(entry.inventory.char_skills).split(",");
         for each(var skill:String in skills.split(","))
         {
            if(skill == "" || owned.indexOf(skill) < 0)
            {
               return {"status":2,"result":"Equip at least one owned skill."};
            }
         }
         entry.gear.skills = skills;
         this.writeSave(profile);
         return {"status":1};
      }

      private function buySkill(id:int, skillId:String) : Object
      {
         var profile:Object = this.readSave();
         var entry:Object = this.findCharacter(profile,id);
         var summary:Object = entry.summary;
         var owned:Array = String(entry.inventory.char_skills).split(",");
         var skill:Object = SkillLibrary.getSkillInfo(skillId);
         if(skill.skill_id != skillId || !skill.skill_buyable)
         {
            return this.failure("Unknown or unavailable skill.");
         }
         if(owned.indexOf(skillId) >= 0)
         {
            return {"status":2};
         }
         var elements:Array = ["","wind","fire","thunder","earth","water"];
         var element:String = String(skill.skill_type).toLowerCase();
         if(elements.indexOf(element) > 0 && elements[int(summary.character_element_1)] != element)
         {
            return {"status":4};
         }
         if(int(skill.skill_level) > int(summary.character_level))
         {
            return {"status":5};
         }
         if(int(skill.skill_price_tokens) > 0 || int(skill.skill_price_gold) > int(summary.character_gold))
         {
            return {"status":3};
         }
         summary.character_gold = int(summary.character_gold) - int(skill.skill_price_gold);
         owned.push(skillId);
         entry.inventory.char_skills = owned.join(",");
         this.writeSave(profile);
         return {"status":1,"data":{
            "character_gold":String(summary.character_gold),"account_tokens":0,
            "character_element_1":summary.character_element_1,
            "character_element_2":summary.character_element_2,
            "character_element_3":summary.character_element_3
         }};
      }

      private function equipGear(args:Array) : Object
      {
         var profile:Object = this.readSave();
         var entry:Object = this.findCharacter(profile,int(args[0]));
         var slots:Array = ["weapon","back_item","clothing","accessory","hairstyle"];
         var inventories:Array = ["char_weapons","char_back_items","char_sets","char_accessories","char_hairs"];
         for(var index:int = 0; index < slots.length; index++)
         {
            var itemId:String = String(args[index + 2]);
            var slot:String = slots[index];
            if(itemId != entry.gear[slot] && itemId != "" && !this.itemQuantity(String(entry.inventory[inventories[index]]),itemId))
            {
               return {"status":2,"result":"You do not own this item."};
            }
            entry.gear[slot] = itemId;
         }
         entry.gear.hair_color = String(args[7]);
         entry.gear.skin_color = String(args[8]);
         this.writeSave(profile);
         return {"status":1};
      }

      private function itemQuantity(inventory:String, itemId:String) : int
      {
         for each(var row:String in inventory.split(","))
         {
            var fields:Array = row.split(":");
            if(fields[0] == itemId)
            {
               return fields.length > 1 ? int(fields[1]) : 1;
            }
         }
         return 0;
      }

      private function tradeItem(id:int, itemId:String, quantity:int, buying:Boolean) : Object
      {
         var categories:Object = {
            "wpn":"char_weapons","back":"char_back_items","accessory":"char_accessories",
            "set":"char_sets","hair":"char_hairs","item":"char_items",
            "essential":"char_essentials","material":"char_materials"
         };
         var category:String = itemId.split("_")[0];
         if(!categories.hasOwnProperty(category) || quantity < 1 || quantity > 100)
         {
            return {"status":2,"result":"Choose a valid item and quantity."};
         }
         var item:Object = Library.getItemInfo(itemId);
         if(item.item_id != itemId)
         {
            return {"status":2,"result":"Unknown item."};
         }
         var profile:Object = this.readSave();
         var entry:Object = this.findCharacter(profile,id);
         var summary:Object = entry.summary;
         var key:String = categories[category];
         var inventory:String = String(entry.inventory[key]);
         var owned:int = this.itemQuantity(inventory,itemId);
         var cost:int = 0;
         if(buying)
         {
            if(!item.item_buyable || int(item.item_level) > int(summary.character_level) ||
               int(item.item_price_tokens) > 0 || int(item.item_price_prestige) > 0 ||
               int(item.item_price_pvp) > 0 || int(item.item_price_merit) > 0)
            {
               return {"status":2,"result":"This item is unavailable for local gold."};
            }
            cost = int(item.item_price_gold) * quantity;
            if(cost > int(summary.character_gold) || (category == "hair" && owned + quantity > 1))
            {
               return {"status":2,"result":"You cannot buy that amount."};
            }
            owned += quantity;
         }
         else
         {
            if(!item.item_sellable || quantity > owned || (quantity == owned &&
               (entry.gear.weapon == itemId || entry.gear.back_item == itemId ||
                entry.gear.clothing == itemId || entry.gear.accessory == itemId ||
                entry.gear.hairstyle == itemId)))
            {
               return {"status":2,"result":"You cannot sell that item while equipped or unowned."};
            }
            cost = -int(item.item_sell_price) * quantity;
            owned -= quantity;
         }
         var rows:Array = [];
         for each(var row:String in inventory.split(","))
         {
            if(row != "" && row.split(":")[0] != itemId)
            {
               rows.push(row);
            }
         }
         if(owned > 0)
         {
            rows.push(category == "hair" ? itemId : itemId + ":" + owned);
         }
         entry.inventory[key] = rows.join(",");
         summary.character_gold = int(summary.character_gold) - cost;
         this.writeSave(profile);
         return {"status":1,"data":{"character_gold":String(summary.character_gold)}};
      }
   }
}
