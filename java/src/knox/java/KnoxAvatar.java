package knox.java;

import java.lang.reflect.Field;
import java.util.Collections;
import java.util.Locale;
import java.util.Map;
import java.util.WeakHashMap;

import me.zed_0xff.zombie_buddy.Patch;

import se.krka.kahlua.integration.annotations.LuaMethod;
import zombie.characters.CharacterTimedActions.BaseAction;
import zombie.characters.IsoGameCharacter;
import zombie.characters.WornItems.WornItems;
import zombie.characters.animals.IsoAnimal;
import zombie.core.skinnedmodel.ModelManager;
import zombie.core.skinnedmodel.advancedanimation.AnimatedModel;
import zombie.core.skinnedmodel.animation.AnimationPlayer;
import zombie.core.skinnedmodel.model.Model;
import zombie.core.skinnedmodel.model.ModelInstance;
import zombie.core.skinnedmodel.population.ClothingItem;
import zombie.core.skinnedmodel.population.OutfitManager;
import zombie.core.skinnedmodel.population.PopTemplateManager;
import zombie.core.skinnedmodel.visual.BaseVisual;
import zombie.core.skinnedmodel.visual.ItemVisual;
import zombie.core.skinnedmodel.visual.ItemVisuals;
import zombie.inventory.InventoryItem;
import zombie.inventory.types.HandWeapon;
import zombie.scripting.objects.ItemReplacement;
import zombie.ui.UI3DModel;

/**
 * The character model in the Knox screen repeats everything the character
 * does in the world: walking, aiming, eating, bandaging, any action.
 *
 * The game's AnimationPlayer can copy its pose from a parent player every
 * update (parentPlayer, used for attached models). The screen's model gets
 * the character's own player as its parent, so it shows the same pose, while
 * keeping its own facing (towards the camera). Its own "player-avatar" idle
 * keeps running underneath, only its bones are replaced.
 *
 * What the character holds is picked the way ModelManager does it for the
 * world model (weapon, an action's props such as a rag or a book), and put in
 * the model's hands by name.
 */
public class KnoxAvatar {

    private static Field animatedModelField;
    private static Field modelInstanceField;

    // Only during the inventory avatar's synchronous setCharacter (author, 2026-12-29).
    // The health model and the world can show the same character at the same time.
    private static AnimatedModel fittingModel;
    private static ItemVisuals fittingOutfit;

    /** Hand models of the screen's models (others are left alone). */
    public static final Map<AnimatedModel, String[]> HANDS = Collections.synchronizedMap(new WeakHashMap<>());

    static AnimatedModel modelOf(UI3DModel ui) {
        try {
            if (animatedModelField == null) {
                animatedModelField = UI3DModel.class.getDeclaredField("animatedModel");
                animatedModelField.setAccessible(true);
            }
            return (AnimatedModel) animatedModelField.get(ui);
        } catch (ReflectiveOperationException | RuntimeException e) {
            return null;
        }
    }

    /** B42 registers each UI3DModel on construction. Removing its panel from UIManager
     * does not unregister it, and the listener keeps the whole screen alive (author, 30 Dec 2026). */
    @LuaMethod(name = "knoxAvatarRelease", global = true)
    public static void knoxAvatarRelease(UI3DModel ui) {
        OutfitManager manager = OutfitManager.instance;
        if (manager != null && ui != null) manager.removeClothingItemListener(ui);
    }

    /** Fade the equipment model with the inventory behind Settings (2026-12-11). */
    @LuaMethod(name = "knoxAvatarAlpha", global = true)
    public static void knoxAvatarAlpha(UI3DModel ui, double opacity) {
        AnimatedModel model = ui == null ? null : modelOf(ui);
        if (model != null) model.setAlpha((float) Math.max(0, Math.min(1, opacity)));
    }

    /**
     * Copy (on) or stop copying (off) the character's pose. Call every frame:
     * either player can be replaced when models change. Returns true while
     * the pose is copied.
     */
    @LuaMethod(name = "knoxAvatarMirror", global = true)
    public static boolean knoxAvatarMirror(UI3DModel ui, IsoGameCharacter chr, boolean on) {
        AnimatedModel model = ui == null ? null : modelOf(ui);
        // (the author's game 2026-11-11: the Health tab's first frame - the model's visual not set
        // yet, getAnimationPlayer threw a NullPointerException into the error window)
        if (model == null || model.getVisual() == null || !model.hasAnimationPlayer()) return false;
        AnimationPlayer own = model.getAnimationPlayer();
        AnimationPlayer src = (on && chr != null) ? chr.getAnimationPlayer() : null;
        // same skeleton only: the copy walks both bone arrays
        if (src != null && (src == own || !src.isReady() || !own.isReady()
                || src.boneTransforms == null || own.boneTransforms == null
                || src.boneTransforms.length != own.boneTransforms.length
                || src.isBoneTransformsNeedFirstFrame())) {
            src = null;
        }
        if (own.parentPlayer != src) own.parentPlayer = src;
        return src != null;
    }

    static String staticModel(InventoryItem item, boolean overrideHandModels, ItemReplacement hand) {
        if (item == null) return "";
        if (item instanceof HandWeapon && item.getClothingItem() == null) {
            String s = ((HandWeapon) item).getStaticModel();
            return s == null ? "" : s;
        }
        if (overrideHandModels && item.getStaticModel() != null) return item.getStaticModel();
        // an item held with a hand pose of its own (primaryAnimMask / secondaryAnimMask:
        // a flashlight of Tactical Flashlight Animation) - the world shows its model by
        // that mask (ModelManager.addMaskingModel); the model here had empty hands (the
        // author, 2026-10-29)
        if (hand != null && hand.maskVariableValue != null && !hand.maskVariableValue.isEmpty()
                && hand.clothingItem == null) {
            String s = item.getStaticModel();
            if (s != null && !s.trim().isEmpty()) return s;
        }
        return "";
    }

    /** Models in the character's hands right now, "primary|secondary" ("" = none). */
    @LuaMethod(name = "knoxAvatarHands", global = true)
    public static String knoxAvatarHands(IsoGameCharacter chr) {
        if (chr == null) return "|";
        InventoryItem primary = chr.getPrimaryHandItem();
        InventoryItem secondary = chr.getSecondaryHandItem();
        if (chr.isHideWeaponModel()) {
            primary = null;
            secondary = null;
        }
        if (chr.isHideEquippedHandL()) secondary = null;
        if (chr.isHideEquippedHandR()) primary = null;
        String p = null, s = null;
        boolean override = false;
        BaseAction action = chr.getCharacterActions().isEmpty() ? null : chr.getCharacterActions().get(0);
        if (action != null && action.overrideHandModels) {
            override = true;
            primary = action.getPrimaryHandItem();
            if (primary == null && action.getPrimaryHandMdl() != null) p = action.getPrimaryHandMdl();
            secondary = action.getSecondaryHandItem();
            if (secondary == null && action.getSecondaryHandMdl() != null) s = action.getSecondaryHandMdl();
        }
        if (chr.overridePrimaryHandModel != null && !chr.overridePrimaryHandModel.isEmpty()) {
            override = true;
            p = chr.overridePrimaryHandModel;
        }
        if (chr.overrideSecondaryHandModel != null && !chr.overrideSecondaryHandModel.isEmpty()) {
            override = true;
            s = chr.overrideSecondaryHandModel;
        }
        if (p == null) p = staticModel(primary, override, primary == null ? null : primary.getItemReplacementPrimaryHand());
        if (s == null) s = secondary == primary ? "" : staticModel(secondary, override,
                secondary == null ? null : secondary.getItemReplacementSecondHand());
        return p + "|" + s;
    }

    /** Put models in the screen model's hands (applied by its next setCharacter). */
    @LuaMethod(name = "knoxAvatarSetHands", global = true)
    public static void knoxAvatarSetHands(UI3DModel ui, String primary, String secondary) {
        AnimatedModel model = ui == null ? null : modelOf(ui);
        if (model == null) return;
        String p = primary == null || primary.isEmpty() ? null : primary;
        String s = secondary == null || secondary.isEmpty() ? null : secondary;
        HANDS.put(model, new String[] {p, s});
        model.setPrimaryHandModelName(p);
        model.setSecondaryHandModelName(s);
    }

    @LuaMethod(name = "knoxAvatarBlend", global = true)
    public static boolean knoxAvatarBlend(UI3DModel ui, double phase, double value) {
        return KnoxFitting.queue(ui, (int) phase, value);
    }

    /** B42 resolves slots, exclusive layers and their draw order on a separate worn list.
     * Only the UI model's visuals change. Never equip the candidate on the character. */
    @LuaMethod(name = "knoxAvatarTryOn", global = true)
    public static boolean knoxAvatarTryOn(UI3DModel ui, IsoGameCharacter chr, InventoryItem item) {
        return fit(ui, chr, item, null);
    }

    // Author 2026-12-29. A clothing-extra row uses B42's shared tooltip sample.
    // Never dress that sample, transfer its contents or run a clothing action on hover.
    @LuaMethod(name = "knoxAvatarTryVariant", global = true)
    public static boolean knoxAvatarTryVariant(UI3DModel ui, IsoGameCharacter chr, InventoryItem original,
                                               InventoryItem sample) {
        return original != null && fit(ui, chr, sample, original);
    }

    private static boolean fit(UI3DModel ui, IsoGameCharacter chr, InventoryItem item, InventoryItem original) {
        AnimatedModel model = ui == null ? null : modelOf(ui);
        if (model == null || chr == null || item == null || fittingModel != null || !HANDS.containsKey(model)) return false;
        try {
            if (!item.IsClothing() || item.getBodyLocation() == null || chr.getWornItems().contains(item)
                    || chr.getBodyLocationGroup().getLocation(item.getBodyLocation()) == null) return false;
            WornItems outfit = new WornItems(chr.getWornItems());
            if (original != null) {
                if (!original.IsClothing() || original.isBroken() || original.getVisual() == null) return false;
                // Open coats, hoods and left/right pieces can move to a different slot.
                // The old piece must leave the *copy* even when the slots can coexist.
                outfit.remove(original);
            }
            outfit.setItem(item.getBodyLocation(), item);
            ItemVisuals visuals = new ItemVisuals();
            for (int i = 0; i < outfit.size(); i++) {
                InventoryItem part = outfit.get(i).getItem();
                ItemVisual source = part.getVisual();
                if (source == null) {
                    if (part == item) return false;
                    continue;
                }
                ItemVisual copy;
                if (original != null && part == item) {
                    // Copy the real fabric, dye, decal, blood, dirt, holes and patches.
                    // Only the shape and its script identity come from the menu.
                    copy = new ItemVisual(original.getVisual());
                    copy.setItemType(item.getFullType());
                    copy.setClothingItemName(source.getClothingItemName());
                    copy.setAlternateModelName(source.getAlternateModelName());
                } else {
                    copy = new ItemVisual(source);
                }
                copy.setInventoryItem(part);
                visuals.add(copy);
            }
            fittingOutfit = visuals;
            fittingModel = model;
            ui.setCharacter(chr);
            return true;
        } catch (RuntimeException e) {
            // A modded garment without a usable location or visual: show the usual outfit.
            return false;
        } finally {
            fittingModel = null;
            fittingOutfit = null;
        }
    }

    /**
     * The world model applies a hand item's model script scale
     * (ModelManager.addStaticForcedTex -> applyModelScriptScale); AnimatedModel
     * doesn't, so items with a scaled script (bacon, a sheet...) came out huge.
     * Applied here to the props just added to one of our models.
     */
    public static void finishEquipment(AnimatedModel model) {
        String[] h = HANDS.get(model);
        if (h == null) return;
        try {
            if (modelInstanceField == null) {
                modelInstanceField = AnimatedModel.class.getDeclaredField("modelInstance");
                modelInstanceField.setAccessible(true);
            }
            ModelInstance root = (ModelInstance) modelInstanceField.get(model);
            if (root == null || root.sub == null) return;
            useLayeredClothing(model, root);
            for (ModelInstance mi : root.sub) {
                if (h[0] != null && "Bip01_Prop1".equals(mi.parentBoneName)) mi.applyModelScriptScale(h[0]);
                if (h[1] != null && "Bip01_Prop2".equals(mi.parentBoneName)) mi.applyModelScriptScale(h[1]);
            }
        } catch (ReflectiveOperationException | RuntimeException e) {
            // Keep the game's preview if its model instance is unavailable.
        }
    }

    // AnimatedModel always uses the base clothing mesh. The world uses an
    // alternate mesh for some layers, e.g. knee pads over jeans (author, 2026-12-11).
    private static void useLayeredClothing(AnimatedModel avatar, ModelInstance root) {
        IsoGameCharacter chr = avatar.getCharacter();
        if (chr == null) return;
        ItemVisuals worn = avatar == fittingModel ? fittingOutfit : null;
        ModelManager models = ModelManager.instance;
        for (ModelInstance part : root.sub) {
            ItemVisual visual = part.getItemVisual();
            ClothingItem clothing = visual == null ? null : visual.getClothingItem();
            if (clothing == null || part.model == null) continue;
            String mesh = clothing.getAltModel(avatar.isFemale());
            if (mesh == null || mesh.isBlank()) continue;
            if (worn == null) {
                worn = new ItemVisuals();
                chr.getItemVisuals(worn);
            }
            if (!PopTemplateManager.instance.isItemModelAlt(chr.getBodyLocationGroup(), worn, visual)) continue;
            mesh = mesh.replace('\\', '/').toLowerCase(Locale.ENGLISH);
            String texture = visual.getTextureChoice(clothing);
            boolean isStatic = part.model.isStatic;
            Model alt = models.tryGetLoadedModel(mesh, texture, isStatic, clothing.shader, false);
            if (alt == null) {
                models.loadAdditionalModel(mesh, texture, isStatic, clothing.shader);
                alt = models.getLoadedModel(mesh, texture, isStatic, clothing.shader);
            }
            if (alt != null) part.init(alt, null, part.animPlayer);
        }
    }

    @Patch(className = "zombie.core.skinnedmodel.advancedanimation.AnimatedModel", methodName = "DoCharacterModelEquipped")
    public static class EquippedScale {
        @Patch.OnExit
        public static void exit(@Patch.This AnimatedModel self) {
            if (!HANDS.isEmpty()) finishEquipment(self);
        }
    }

    /**
     * A bag held in a hand (a briefcase, a duffel carried by its handle) is no
     * prop: the world model shows it as a clothing item of its own
     * (ReplaceInPrimaryHand / ReplaceInSecondHand, ModelManager.addMaskingModel).
     * The character's item visuals hold worn things only, so the screen's model
     * showed empty hands. Its visuals get those held items too, the way the
     * game itself names them (ItemVisual alternate model "RightHand" / "LeftHand").
     */
    public static void addHeldVisuals(AnimatedModel model, ItemVisuals visuals) {
        IsoGameCharacter chr = model.getCharacter();
        if (chr == null || visuals == null) return;
        // AnimatedModel.setCharacter has just filled its own list from the player.
        if (model == fittingModel) {
            visuals.clear();
            visuals.addAll(fittingOutfit);
        }
        InventoryItem primary = chr.getPrimaryHandItem();
        InventoryItem secondary = chr.getSecondaryHandItem();
        if (chr.isHideWeaponModel()) {
            primary = null;
            secondary = null;
        }
        if (chr.isHideEquippedHandL()) secondary = null;
        if (chr.isHideEquippedHandR()) primary = null;
        BaseAction action = chr.getCharacterActions().isEmpty() ? null : chr.getCharacterActions().get(0);
        if (action != null && action.overrideHandModels) return;   // the action's props instead
        addHeld(visuals, primary, primary == null ? null : primary.getItemReplacementPrimaryHand(), "RightHand");
        if (secondary != primary) {
            addHeld(visuals, secondary, secondary == null ? null : secondary.getItemReplacementSecondHand(), "LeftHand");
        }
    }

    static void addHeld(ItemVisuals visuals, InventoryItem item, ItemReplacement replacement, String hand) {
        if (item == null || replacement == null || replacement.clothingItem == null) return;
        for (int i = 0; i < visuals.size(); i++) {
            ItemVisual v = visuals.get(i);
            if (v.getInventoryItem() == item && hand.equals(v.getAlternateModelName())) return;   // there already
        }
        ItemVisual v = item.getVisual() != null ? new ItemVisual(item.getVisual()) : new ItemVisual();
        if (v.getItemType() == null) v.setItemType(item.getFullType());
        v.setAlternateModelName(hand);
        v.setInventoryItem(item);
        visuals.add(v);
    }

    @Patch(className = "zombie.core.skinnedmodel.advancedanimation.AnimatedModel", methodName = "setModelData")
    public static class HeldBags {
        @Patch.OnEnter
        public static void enter(@Patch.This AnimatedModel self, @Patch.Argument(0) BaseVisual baseVisual,
                                 @Patch.Argument(1) ItemVisuals itemVisuals, @Patch.Argument(2) IsoAnimal animal) {
            if (HANDS.containsKey(self)) addHeldVisuals(self, itemVisuals);
        }
    }
}
