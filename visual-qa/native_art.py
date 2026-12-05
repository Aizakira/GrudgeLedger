"""Optional WoW Classic reference textures for offline previews; never packaged."""
from hashlib import sha256
from pathlib import Path
from urllib.request import urlopen


CACHE = Path(__file__).resolve().parent / "renders" / "native"
# Git mirror of the extracted Blizzard UI, Classic 1.13.5 (34911).
SOURCE = "https://raw.githubusercontent.com/Gethe/wow-ui-textures/312a6e61bab69370c65ccc0a08f1075d62196294/"
TEXTURES = {
    "TARGETINGFRAME/UI-RaidTargetingIcon_1.PNG": "94ce28b48e47d0aeffb0b3e753b819e8362f75b43cba4c66bc5d9243b702d0cc",
    "ACHIEVEMENTFRAME/UI-Achievement-IconFrame.PNG": "78a47130332791b276b1b6474a191cebfd16a56770850f3d1e6dcd4006fd657e",
    "ICONS/Ability_DualWield.PNG": "2af79363ad391968679b5b92a001cff742a4d6b1cb823b60fc02d87c5b4b0149",
    "ICONS/Ability_Rogue_FeignDeath.PNG": "7cfd14b389e89fd21da4dd8c854ba23d34bb080d79af89807b6589f78dd41e18",
    "ICONS/Ability_Warrior_Challange.PNG": "a0d2479627399aec6027fbeac857e8000741b4b80d19c284b819a4e761eb50ef",
    "ICONS/Ability_Warrior_Charge.PNG": "bcf188e59dfaf2f1112969ed4a8ead480be24f83939dbe9304eb726b06ffb033",
    "ICONS/INV_Misc_Book_09.PNG": "a0dc6f294133afd3cbf5a54389fe55cb3123a643678d9594469615b63f10d300",
    "ICONS/INV_BannerPVP_01.PNG": "18027f556553dc228cedea513f5eb45388cbe8d2786efc4f49f163116afa00da",
    "ICONS/INV_BannerPVP_02.PNG": "3d0b96afed9b0c9007c21d18138c9de55705fb9624b882e4cb82590442c880d2",
    "Buttons/UI-OptionsButton.PNG": "f4afedd1e3669d860d3f31e705ffd79fef054cf50a696b38bb06b6a901701e8f",
    "Buttons/UI-ScrollBar-ScrollDownButton-Up.PNG": "33b783b69a9c1744ce967c309af3e669bb8accc24453aacc158aa265e72b8989",
    "Buttons/UI-Quickslot2.PNG": "a9d4a63d00423f73b9dfc35454647d8f69241ba9b0e8feda1cd0a749e6ef6669",
    "CHARACTERFRAME/TempPortraitAlphaMask.PNG": "6b65ef6abb7899cd31fa2ecd1774aa747ecfc21b84f86159861805806a634f31",
    "ICONS/INV_Misc_QuestionMark.PNG": "6da3bffad0892ec7d7de4d0faac52939706f3ca81a56d818cea9bd611067a282",
    "Glues/CHARACTERCREATE/CharacterCreateIcons.PNG": "6b5b3ac6495c18157f1d65c01930d72cb69081cbed7ac23dda10a0d99fa24455",
    "Glues/CHARACTERCREATE/UI-CHARACTERCREATE-CLASSES.PNG": "484a654dcac5b59a43d83a246402e8b43222905759d7ab0255aec1a60962cc0f",
    "MINIMAP/MiniMap-TrackingBorder.PNG": "ae9c3f0136d0a2d0d4cb44e896762111f54812bcb1a219b8db40595fb15cc1b8",
    "MINIMAP/UI-Minimap-Background.PNG": "b998f84f7576ac840b1f0e9b6ae3bf193dcbc094bd29e1909e4bac3eef454bac",
}
# The gestures' icons (Social.lua), from the Forever client's own branch.
FOREVER = "https://raw.githubusercontent.com/Gethe/wow-ui-textures/04522546e468ac33a7685d5ee5a5f47a9404da76/"
GESTURES = {
    "ICONS/INV_Misc_Eye_01.PNG": "bfd1dc286f608fa497d71c9e4c3fa0982c894e50359d8fd00bf1dadf9871eb6b",
    "ICONS/Spell_Holy_DivineSpirit.PNG": "d13bd8658ac51d71dde53c927e09ede9d6fc0467740221c85a9d701d075c4177",
    "ICONS/Spell_Nature_FaerieFire.PNG": "bc0ed88dbf2e24eb9f2d4d57f72bdfe8d1b2a048476cbf61950f2db9167d542e",
    "ICONS/INV_Misc_Gift_01.PNG": "edea7514f454cf6acc9a17b3ad57cb5b61bace16c97b2f33db54f6ee637ba705",
    "ICONS/Spell_Holy_SealOfProtection.PNG": "ab435dfde8bf6f5b2d2993175be098d28815635ac5ead5490bab694553789158",
    "ICONS/Spell_Holy_PrayerOfHealing.PNG": "e14e451a2590f658bbd8e5e2857b3371eb13379bfe67bb1ee59cce4867947af3",
    "ICONS/INV_Drink_05.PNG": "5d7cfc7ebf27fbf0154859e4e2f3f17bb9ddad99be5789ef86ee8818f3bd81c8",
    "ICONS/Spell_Holy_LayOnHands.PNG": "37edeb90da54cf5f0dcdc62ad0037f59669518ad42f5121c74c3fe98e938e4cd",
    "ICONS/Achievement_Halloween_Smiley_01.PNG": "22798a8ed404babcc31015b9271359d77c7951d3c5d70bbff1cebd5a7cda0642",
    "ICONS/INV_ValentinesCard01.PNG": "960d83f5fd1fc4140ffff9be2b609fa3acb6c7a5e51fc7846fbc942683119a49",
    "ICONS/INV_RoseBouquet01.PNG": "35e304fea9857a340965dcef2ae6b615cc744f7dd299174694f0d7005714c4ca",
    "ICONS/Ability_Hunter_BeastSoothe.PNG": "71758b98ee54d6e49045c581bc3a4d205bb21af48605e5a418fced74cc34ff45",
    "ICONS/Spell_Nature_Sleep.PNG": "b365b60208d516409830b5c6e9fcb1b51e4d35524aa5e3fa8fd6946ec6635fbf",
    "ICONS/Spell_Nature_CorrosiveBreath.PNG": "4222d4d5590ce64f44d457a578301a236b98d86e2d5eff0c5ba2f0d8b48e6ba3",
    "ICONS/INV_Mask_01.PNG": "6153184ce195b3eee94de33e663f1223d594b98406185d85cffbf9a907e33b6b",
    "ICONS/Spell_Holy_Stoicism.PNG": "4f226327c1696579b4b674d58d47b9191332dbe01e539b883b7462771306ad85",
    "ICONS/Ability_Warrior_BattleShout.PNG": "2b0d0d63f1debebd63e8dfacb4fecea213fa3886af471bc840110b9030530462",
    "ICONS/Ability_Physical_Taunt.PNG": "082a10218d4fd45e80dbd0b3319bf6f6a2fd338dc45610e6dba1c33b7c656693",
    "ICONS/INV_Gauntlets_04.PNG": "f9cb034bf754a0cad5daadae01635be64499980c6f9db4890da345d82d8519a4",
    "ICONS/Ability_Warrior_Revenge.PNG": "9a01f23a9d66a0bcec82d6ac9c4aec8ac4e1281daf25ab82151142c6716da43b",
    "ICONS/Ability_Druid_ChallangingRoar.PNG": "b11cb92d8e0825a3eaa86edb3a35284deff08d70e0eea32c414fb8e924be8b3a",
    "ICONS/SPELL_SHADOW_MINDSTEAL.PNG": "da3effb2502b420cad133613770cc3a849b44c4918616609b8baca8a70ef372a",
    "ICONS/INV_Misc_Food_24.PNG": "e1af5d5574a530d83773cbac41dc00deb77d7e7ad9a3fb51405b46cfd22a7c82",
    "ICONS/Ability_Vanish.PNG": "75c40944ffca1e48afddc48d5eab7c98a674d75ec866e3a64372b6a996e50873",
    "ICONS/Spell_Shadow_Charm.PNG": "44a32c69220937d63de4fb90dcb8a8478714301d33531c507876c332733f15cf",
    "ICONS/Spell_Magic_PolymorphChicken.PNG": "037d795f630043e6d02e2db1bd90a293e2c3b6d53ca137fa1a59a2ea38a5f525",
    "ICONS/INV_Misc_Food_15.PNG": "99797bab5ff4b67ce9dd548a973b6a787d97ada8fd609772fb865d34f9a6f74a",
    "ICONS/Spell_Holy_FistOfJustice.PNG": "8cd0ad019f02921d90b66cc00d3ea6c2ad9f9de6d9781276ecd0dc88583c5d4e",
    "ICONS/INV_Weapon_ShortBlade_05.PNG": "1eab0c69796b586bbc3bb363b2b7e03249ced68efe441ad542119cf5bb5f2c9b",
    "ICONS/INV_Crown_01.PNG": "96fd0e72a125629d45a4cfa63255af3adf3d27f1c50befcbad8699ed00a2244a",
    "ICONS/INV_Misc_Drum_04.PNG": "c457701263d05e7b46f1fcc86c99f7da91aff78c25d4c8969d9c04f50164256b",
    "ICONS/INV_Misc_Horn_01.PNG": "9fcb2644b4fa29aa052cbfeaf755362daf29242ed96ae85b22377b38f3d5e7eb",
}
TEXTURES.update(GESTURES)
PATHS = {("interface/" + name[:-4]).lower(): CACHE / name for name in TEXTURES}

if __name__ == "__main__":
    for name, expected in TEXTURES.items():
        dest = CACHE / name
        if dest.is_file() and sha256(dest.read_bytes()).hexdigest() == expected:
            continue
        with urlopen((FOREVER if name in GESTURES else SOURCE) + name, timeout=20) as response:
            data = response.read(512 * 1024)
        if sha256(data).hexdigest() != expected:
            raise ValueError("Unexpected contents for " + name)
        dest.parent.mkdir(parents=True, exist_ok=True)
        dest.write_bytes(data)
    print(f"{len(TEXTURES)} verified reference textures available in {CACHE}")
