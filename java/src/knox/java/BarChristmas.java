package knox.java;

import zombie.core.skinnedmodel.population.ClothingItem;
import zombie.core.skinnedmodel.visual.ItemVisual;
import zombie.core.skinnedmodel.visual.ItemVisuals;
import zombie.scripting.ScriptManager;
import zombie.scripting.objects.Item;
import zombie.scripting.objects.ItemBodyLocation;

/** 23 Dec, author. Replace only the on-stage clothes on a freshly read hero.
 * Keep the original save, hover portrait, inventory and camp entirely separate. */
final class BarChristmas {
    private static final String[][] SUITS = {
        {"Base.Trousers_Santa", "Base.JacketLong_Santa", "Base.Hat_SantaHat"},
        {"Base.Trousers_SantaGreen", "Base.JacketLong_SantaGreen", "Base.Hat_SantaHatGreen"}
    };

    static boolean ready(boolean green) {
        boolean waiting = false;
        for (String type : SUITS[green ? 1 : 0]) {
            Item item = ScriptManager.instance.getItem(type);
            if (item == null) return true; // missing altogether: dress normally
            ClothingItem ci = item.getClothingItemAsset();
            if (ci == null) {
                waiting = true;
            } else if (ci.isEmpty()) {
                waiting = true;
                KnoxMenu.CLOTHES_HURRY.add(ci.getPath().getPath());
                if (KnoxMenu.CLOTHES_ASKED.add(ci)) ci.getAssetManager().load(ci);
            }
        }
        return !waiting;
    }

    static void suit(KnoxMenu.Owner hero, boolean green) {
        ItemVisuals items = new ItemVisuals();
        for (String type : SUITS[green ? 1 : 0]) {
            Item item = ScriptManager.instance.getItem(type);
            ClothingItem ci = item == null ? null : item.getClothingItemAsset();
            if (ci == null || !ci.isReady()) return; // the suit is all or nothing
            ItemVisual v = new ItemVisual();
            v.setItemType(type);
            v.setClothingItemName(ci.mame);
            v.pickUninitializedValues(ci);
            items.add(v);
        }
        for (ItemVisual v : hero.items) {
            Item item = v == null ? null : v.getScriptItem();
            if (item == null) continue;
            ItemBodyLocation slot = item.getBodyLocation();
            if (slot == ItemBodyLocation.SHOES || slot == ItemBodyLocation.SOCKS
                    || slot == ItemBodyLocation.EYES
                    || slot == ItemBodyLocation.BACK || item.canBeEquipped == ItemBodyLocation.BACK)
                items.add(v);
        }
        hero.items.clear();
        hero.items.addAll(items);
    }
}
