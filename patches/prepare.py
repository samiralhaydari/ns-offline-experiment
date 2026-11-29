import re
from pathlib import Path

AS3_PATCHES = (
    "Managers.AppManager", "Storage.StorageLoader", "Storage.MissionLibrary",
    "id.ninjasage.Util", "Panels.CharacterSelect", "Panels.CharacterCreate",
    "Popups.CharacterDelete", "Panels.HUD", "Panels.Village",
    "id.ninjasage.tasks.core.ColorCheckTask", "id.ninjasage.features.RealtimeChat",
    "id.ninjasage.pvp.PvPSocket", "Panels.UI_Option",
)

def replace_once(text, original, replacement):
    if text.count(original) != 1:
        raise ValueError(f"Expected one match in the pinned SWF: {original}")
    return text.replace(original, replacement, 1)

def replace_method(text, declaration, body):
    start = text.index(declaration)
    opening = text.index("\n      {\n", start)
    closing = text.index("\n      }", opening)
    return text[:opening] + "\n      {\n" + body + text[closing:]

def line(original, replacement):
    return lambda text: replace_once(text, original, replacement)

def block(declaration, body):
    return lambda text: replace_method(text, declaration, body)

def hide_after(pattern, names):
    buttons = ",".join(f"this.{name}" for name in names)
    return line(pattern, pattern + f'''
         for each(var offlineButton:* in [{buttons}])
         {{
            if(offlineButton != null)
            {{
               offlineButton.visible = false;
            }}
         }}''')

def remove_browser_links(text):
    return re.sub(r"navigateToURL\(new URLRequest\([^\n]*\)\);", "return;", text)

def prepare(as_root, pcode_root, output):
    output.mkdir(parents=True, exist_ok=True)
    args = []

    # Keep the document class timeline and method signatures. These body IDs
    # belong to the verified input SWF and must be applied before class edits.
    pcode = [part.strip() for part in (pcode_root / "scripts" / "main.pcode").read_text(encoding="utf-8").splitlines()]
    for name, body_id in (("amnestyRedirect", 9669), ("customerServiceRedirect", 9670), ("logout", 9671)):
        method_name = pcode.index(f'name "main/{name}"')
        body_start = pcode.index("body", method_name)
        body_end = pcode.index("end ; body", body_start)
        body = pcode[body_start:body_end + 1]
        if name == "logout":
            body = [part.replace('"Managers.LoginManager"', '"Panels.CharacterSelect"') for part in body]
        else:
            code_start = body.index("code")
            body = body[:code_start + 1] + ["getlocal0", "pushscope", "returnvoid", "end ; code", "end ; body"]
        signature = pcode[method_name - 1:body_start]
        path = output / f"{name}.pcode"
        path.write_text("\n".join(signature + body + ["end ; method"]) + "\n", encoding="utf-8")
        args.extend(("main", str(path), str(body_id)))

    args.extend(("amf.amfConnect", str(Path(__file__).resolve().with_name("amfConnect.as"))))

    edits = {
        "Managers.AppManager": [
            line("import Storage.StorageLoader;", "import Storage.StorageLoader;\n   import Storage.Character;"),
            line("this.tasks = [new InitTask(this.main,this.stage),new VersionCheckTask(this.main),new StorageLoader(),new ColorCheckTask(),new ImageDownloadTask(this.main),true ? new StorageDeleteTask() : null];",
                 "this.tasks = [new InitTask(this.main,this.stage),new StorageLoader()];"),
            line('this.main.loadPanel("Managers.LoginManager");',
                 'Character.account_id = "local";\n'
                 '         Character.sessionkey = "local";\n'
                 '         Character.hide_event = [];\n'
                 '         Character.features = [];\n'
                 '         Character.clan_season_number = "";\n'
                 '         Character.crew_season_number = "";\n'
                 '         Character.sw_season_number = "";\n'
                 '         this.main.loadPanel("Panels.CharacterSelect");'),
        ],
        "Storage.StorageLoader": [
            line('return "https://ninjasage.test/game_data/" + param1 + _loc2_;',
                 'return "app:/game_data/" + param1;'),
            line('         var _loc1_:* = Zlib.compress(JSON.stringify(this.s));\n'
                 '         AppManager.getInstance().main.amf_manager.service("Analytics.libraries",[_loc1_],null);\n'
                 '         _loc1_.clear();\n', ''),
        ],
        "Storage.MissionLibrary": [
            line('if(!(Boolean(data[item].hasOwnProperty("visible")) && data[item].visible == true))',
                 'if(data[item].msn_visible && data[item].msn_enemy.length > 0)'),
        ],
        "id.ninjasage.Util": [
            block("public static function url(", '''         if(/^(?:https?|wss?|ftp|rtmp):/i.test(param1) || param1.substr(0,2) == "//")
         {
            return "app:/__offline_blocked__";
         }
         if(param1.indexOf("app:/") == 0 || param1.indexOf("app-storage:/") == 0)
         {
            return param1;
         }
         return File.applicationDirectory.resolvePath(param1).url;'''),
        ],
        "Panels.CharacterSelect": [
            lambda text: text.replace('this.txt_account.text = "Premium User";', 'this.txt_account.text = "Local Profile";'),
            block("internal function logOut(", "         flash.desktop.NativeApplication.nativeApplication.exit();"),
            block("internal function playGame(", '''         var game:* = this.main;
         var enterVillage:Function = this.getLoginResponse;
         game.loading(true);
         game.amf_manager.service("SystemLogin.getCharacterData",[Character.char_id,Character.sessionkey],
            function(response:Object):void
            {
               if(response == null || response.status != 1)
               {
                  game.loading(false);
                  game.giveMessage(response != null && response.error ? String(response.error) : "Unable to load the local character.");
                  return;
               }
               try
               {
                  enterVillage(response);
               }
               catch(error:Error)
               {
                  trace("Unable to enter the Village: " + error.getStackTrace());
                  game.giveMessage("Unable to enter the Village: " + error.message);
               }
            });'''),
        ],
        "Panels.CharacterCreate": [
            block("internal function regResponse(", '''         this.main.loading(false);
         if(param1.status == 1)
         {
            this.killEverything();
            parent.removeChild(this);
            this.main.loadPanel("Panels.CharacterSelect");
         }
         else
         {
            this.main.giveMessage(param1.error);
         }'''),
        ],
        "Popups.CharacterDelete": [
            line('this.btn_close.addEventListener(MouseEvent.CLICK,this.closePop);',
                 'this.txt_pass.visible = false;\n         this.btn_close.addEventListener(MouseEvent.CLICK,this.closePop);'),
            block("internal function deleteCharacter(", '''         this.main.loading(true);
         this.main.amf_manager.service("CharacterService.deleteCharacter",[Character.char_id],this.delResponse);'''),
            line('this.main.loadPanel("Managers.LoginManager");', 'this.main.loadPanel("Panels.CharacterSelect");'),
        ],
        "Panels.HUD": [
            hide_after('         this.checkNotification();', (
                "btn_WorldChat", "btn_Social", "btn_Recharge", "btn_Headquarter", "buyTokens",
                "btn_EventMenu", "btn_Mailbox", "btn_DailyRewards", "btn_DailyScratch",
                "btn_DailyRoulette", "btn_DailyStamp", "btn_ContestShop", "btn_WelcomeLogin",
                "btn_ChuninExam", "btn_JouninExam", "btn_SpecialJouninExam",
                "btn_NinjaTutorExam", "btn_ChuninPackages",
            )),
        ],
        "Panels.Village": [
            hide_after('this.eventHandler.addListener(this.btn_Scroll_Senjutsu,MouseEvent.CLICK,this.openPopup,false,0,true);', (
                "btn_Recruit", "btn_Headquarter", "btn_Scroll_Battle", "btn_Scroll_Arena",
                "btn_Scroll_Hunting", "btn_Scroll_Pet", "clanBtn", "btnCrew",
            )),
        ],
        "id.ninjasage.tasks.core.ColorCheckTask": [
            block("public function start(", '''         this.splash = param1;
         Character.rgb_data = {};
         this.complete();'''),
        ],
        "id.ninjasage.features.RealtimeChat": [
            block("public function initSocket(", "         return;"),
            remove_browser_links,
        ],
        "id.ninjasage.pvp.PvPSocket": [
            block("public function connect(", "         return;"),
        ],
        "Panels.UI_Option": [remove_browser_links],
    }

    for name in AS3_PATCHES:
        relative = Path(*name.split(".")).with_suffix(".as")
        text = (as_root / "scripts" / relative).read_text(encoding="utf-8")
        for change in edits[name]:
            text = change(text)
        path = output / relative
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text, encoding="utf-8")
        args.extend((name, str(path)))

    wrapper = output / "RequestWrapper.as"
    wrapper.write_text('''package id.ninjasage
{
   import flash.utils.setTimeout;

   public class RequestWrapper
   {
      public function RequestWrapper(url:String, method:String, payload:Object, callback:Function, headers:Array)
      {
         super();
         if(callback != null)
         {
            setTimeout(callback,1,null,new Error("This feature is unavailable offline."));
         }
      }
   }
}
''', encoding="utf-8")
    args.extend(("id.ninjasage.RequestWrapper", str(wrapper)))

    args_file = output / "replace.txt"
    args_file.write_text("\n".join(args) + "\n", encoding="utf-8")
    return args_file
