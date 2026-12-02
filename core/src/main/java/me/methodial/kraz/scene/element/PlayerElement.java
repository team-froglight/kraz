package me.methodial.kraz.scene.element;

import com.mojang.authlib.GameProfile;
import com.mojang.blaze3d.vertex.PoseStack;
import com.mojang.blaze3d.vertex.VertexConsumer;
import com.mojang.math.Axis;
import me.methodial.kraz.KrazClient;
import me.methodial.kraz.anim.Track;
import me.methodial.kraz.render.pose.BonePoser;
import net.minecraft.client.Minecraft;
import net.minecraft.client.model.PlayerModel;
import net.minecraft.client.model.geom.EntityModelSet;
import net.minecraft.client.model.geom.ModelLayers;
import net.minecraft.client.model.geom.ModelPart;
import net.minecraft.client.player.AbstractClientPlayer;
import net.minecraft.client.renderer.RenderType;
import net.minecraft.client.renderer.texture.OverlayTexture;
import net.minecraft.client.resources.PlayerSkin;
import net.minecraft.core.registries.BuiltInRegistries;
import net.minecraft.nbt.CompoundTag;
import net.minecraft.resources.ResourceLocation;
import net.minecraft.util.Mth;
import net.minecraft.world.entity.HumanoidArm;
import net.minecraft.world.item.ItemDisplayContext;
import net.minecraft.world.item.ItemStack;
import org.jetbrains.annotations.Nullable;
import org.joml.Vector3f;

import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/**
 * A player, with their skin and cape, posed and drawn without a world or an entity (so on the title screen too). It
 * has the same numbers as {@link EntityElement} (head, walk cycle, bones under the same names), and a sneak, a swing
 * of the right arm and idle breathing, as the game animates them.
 *
 * <p>Shows the local player unless given a {@link #setProfile profile} (saved with the scene) or a fixed
 * {@link #setSkin skin} (not saved: it refers to loaded textures).
 */
public final class PlayerElement extends PosedElement<PlayerElement> {
    public static final String TYPE = "player";

    /** Overlays follow the bone they cover; offsets of their own come on top. */
    private static final String[][] OVERLAYS = {{"hat", "head"}, {"jacket", "body"}, {"leftSleeve", "leftArm"},
            {"rightSleeve", "rightArm"}, {"leftPants", "leftLeg"}, {"rightPants", "rightLeg"}};

    private @Nullable GameProfile profile;
    private @Nullable PlayerSkin skin;
    private float headYaw;
    private float headPitch;
    private float limbSwing;
    private float limbAmount;
    private float sneak;
    private float swing;
    private float breathing = 1;
    private float capeLift;
    private ItemStack mainHand = ItemStack.EMPTY;

    private @Nullable PlayerModel<AbstractClientPlayer> wide, slim;
    private int generation = -1;

    @Override
    public String kind() {
        return "player";
    }

    public @Nullable GameProfile profile() {
        return profile;
    }

    /**
     * Whose skin to show; {@code null} for the local player's. A profile without its {@code textures} property (just a
     * UUID and name) is looked up from the session service in the background, and the skin appears once it arrives.
     */
    public PlayerElement setProfile(@Nullable GameProfile profile) {
        this.profile = profile;
        resolving = null;
        touch();
        return this;
    }

    private @Nullable GameProfile resolving;

    /** Fetches the textures of a bare profile once; swaps the filled-in profile in on the render thread. */
    private void resolve(GameProfile bare) {
        if (resolving == bare || bare.getId() == null) {
            return;
        }
        resolving = bare;
        Minecraft mc = Minecraft.getInstance();
        java.util.concurrent.CompletableFuture
                .supplyAsync(() -> mc.getMinecraftSessionService().fetchProfile(bare.getId(), false), net.minecraft.Util.backgroundExecutor())
                .thenAcceptAsync(result -> {
                    if (result != null && profile == bare && result.profile().getProperties().containsKey("textures")) {
                        profile = result.profile();
                        resolving = null;
                        touch();
                    }
                }, mc)
                .exceptionally(e -> null);
    }

    /** Shows exactly this skin whatever the profile, for previews; {@code null} to go by the profile again. */
    public PlayerElement setSkin(@Nullable PlayerSkin skin) {
        this.skin = skin;
        touch();
        return this;
    }

    /** The skin being shown. */
    public PlayerSkin skin() {
        if (skin != null) {
            return skin;
        }
        Minecraft mc = Minecraft.getInstance();
        if (profile != null && !profile.getProperties().containsKey("textures")) {
            resolve(profile);
        }
        return mc.getSkinManager().getInsecureSkin(profile != null ? profile : mc.getGameProfile());
    }

    public float headYaw() {
        return headYaw;
    }

    /** Head yaw in degrees, relative to the body. */
    public PlayerElement setHeadYaw(float degrees) {
        headYaw = degrees;
        touch();
        return this;
    }

    public float headPitch() {
        return headPitch;
    }

    public PlayerElement setHeadPitch(float degrees) {
        headPitch = degrees;
        touch();
        return this;
    }

    public float limbSwing() {
        return limbSwing;
    }

    /** Position in the walk cycle. Animate it upwards to walk on the spot. */
    public PlayerElement setLimbSwing(float value) {
        limbSwing = value;
        touch();
        return this;
    }

    public float limbAmount() {
        return limbAmount;
    }

    /** How strongly the walk cycle shows, 0 (standing still) .. 1 (full stride). */
    public PlayerElement setLimbAmount(float value) {
        limbAmount = value;
        touch();
        return this;
    }

    public float sneak() {
        return sneak;
    }

    /** 0 standing .. 1 sneaking. */
    public PlayerElement setSneak(float value) {
        sneak = value;
        touch();
        return this;
    }

    public float swing() {
        return swing;
    }

    /** Progress of the right arm's attack swing, 0..1; rest at either end. */
    public PlayerElement setSwing(float value) {
        swing = value;
        touch();
        return this;
    }

    public float breathing() {
        return breathing;
    }

    /** How strongly the arms move with the idle animation. */
    public PlayerElement setBreathing(float value) {
        breathing = value;
        touch();
        return this;
    }

    public float capeLift() {
        return capeLift;
    }

    /** Degrees the cape is blown out behind, on top of how it hangs and swings with the walk. */
    public PlayerElement setCapeLift(float degrees) {
        capeLift = degrees;
        touch();
        return this;
    }

    public ItemStack mainHand() {
        return mainHand;
    }

    /** What the right hand holds. Saved by item only, without its components (they need a world's registries). */
    public PlayerElement setMainHand(ItemStack stack) {
        mainHand = stack;
        touch();
        return this;
    }

    @Override
    protected void addProperties(List<ElementProperty<?>> list) {
        list.add(new ElementProperty<Float>("head_yaw", Track.Type.FLOAT, () -> headYaw, this::setHeadYaw));
        list.add(new ElementProperty<Float>("head_pitch", Track.Type.FLOAT, () -> headPitch, this::setHeadPitch));
        list.add(new ElementProperty<Float>("limb_swing", Track.Type.FLOAT, () -> limbSwing, this::setLimbSwing));
        list.add(new ElementProperty<Float>("limb_amount", Track.Type.FLOAT, () -> limbAmount, this::setLimbAmount));
        list.add(new ElementProperty<Float>("sneak", Track.Type.FLOAT, () -> sneak, this::setSneak));
        list.add(new ElementProperty<Float>("swing", Track.Type.FLOAT, () -> swing, this::setSwing));
        list.add(new ElementProperty<Float>("breathing", Track.Type.FLOAT, () -> breathing, this::setBreathing));
        list.add(new ElementProperty<Float>("cape_lift", Track.Type.FLOAT, () -> capeLift, this::setCapeLift));
    }

    @Override
    public void invalidate() {
        wide = slim = null;
    }

    private PlayerModel<AbstractClientPlayer> model(PlayerSkin skin) {
        // Baked layers belong to the resources they were loaded from.
        if (wide == null || slim == null || generation != KrazClient.resourceGeneration()) {
            generation = KrazClient.resourceGeneration();
            EntityModelSet models = Minecraft.getInstance().getEntityModels();
            wide = new PlayerModel<>(models.bakeLayer(ModelLayers.PLAYER), false);
            slim = new PlayerModel<>(models.bakeLayer(ModelLayers.PLAYER_SLIM), true);
            wide.young = slim.young = false;
        }
        return skin.model() == PlayerSkin.Model.SLIM ? slim : wide;
    }

    @Override
    protected float modelScale() {
        return 0.9375f;
    }

    @Override
    protected void draw(Context context, int light, int overlay, int color) {
        PlayerSkin shown = skin();
        PlayerModel<AbstractClientPlayer> model = model(shown);
        pose(model, context.time());

        PoseStack pose = context.pose();
        RenderType type = opacity() >= 1 ? RenderType.entityCutoutNoCull(shown.texture()) : RenderType.entityTranslucent(shown.texture());
        VertexConsumer vertices = context.buffers().getBuffer(type);
        model.renderToBuffer(pose, vertices, light, overlay, color);

        if (!mainHand.isEmpty() && opacity() > 0.5f) {
            // ItemInHandLayer's transform
            pose.pushPose();
            model.translateToHand(HumanoidArm.RIGHT, pose);
            pose.mulPose(Axis.XP.rotationDegrees(-90));
            pose.mulPose(Axis.YP.rotationDegrees(180));
            pose.translate(1 / 16f, 0.125f, -0.625f);
            Minecraft.getInstance().getItemRenderer().renderStatic(mainHand, ItemDisplayContext.THIRD_PERSON_RIGHT_HAND, light,
                    OverlayTexture.NO_OVERLAY, pose, context.buffers(), null, 0);
            pose.popPose();
        }

        ModelPart cloak = BonePoser.bones(model).get("cloak");
        if (shown.capeTexture() != null && cloak != null) {
            pose.pushPose();
            pose.translate(0, 0, 0.125f);
            float walk = Mth.sin(limbSwing * 0.6662f) * 4 * limbAmount;
            pose.mulPose(Axis.XP.rotationDegrees(6 + 20 * limbAmount + walk + 25 * sneak + capeLift));
            pose.mulPose(Axis.YP.rotationDegrees(180));
            RenderType cape = opacity() >= 1 ? RenderType.entitySolid(shown.capeTexture()) : RenderType.entityTranslucent(shown.capeTexture());
            cloak.render(pose, context.buffers().getBuffer(cape), light, OverlayTexture.NO_OVERLAY, color);
            pose.popPose();
        }
    }

    /** HumanoidModel's animation, from this element's numbers rather than an entity's. */
    private void pose(PlayerModel<AbstractClientPlayer> model, float age) {
        Map<String, ModelPart> parts = BonePoser.bones(model);
        learnBones(parts.keySet());
        parts.values().forEach(ModelPart::resetPose);
        model.setAllVisible(true);

        model.head.yRot = headYaw * Mth.DEG_TO_RAD;
        model.head.xRot = headPitch * Mth.DEG_TO_RAD;
        float phase = limbSwing * 0.6662f;
        model.rightArm.xRot = Mth.cos(phase + Mth.PI) * limbAmount;
        model.leftArm.xRot = Mth.cos(phase) * limbAmount;
        model.rightLeg.xRot = Mth.cos(phase) * 1.4f * limbAmount;
        model.leftLeg.xRot = Mth.cos(phase + Mth.PI) * 1.4f * limbAmount;

        if (!mainHand.isEmpty()) {
            model.rightArm.xRot = model.rightArm.xRot * 0.5f - Mth.PI / 10;
        }
        if (swing > 0 && swing < 1) {
            model.body.yRot = Mth.sin(Mth.sqrt(swing) * Mth.TWO_PI) * 0.2f;
            float turn = model.body.yRot;
            model.rightArm.z = Mth.sin(turn) * 5;
            model.rightArm.x = -Mth.cos(turn) * 5;
            model.leftArm.z = -Mth.sin(turn) * 5;
            model.leftArm.x = Mth.cos(turn) * 5;
            model.rightArm.yRot += turn;
            model.leftArm.yRot += turn;
            model.leftArm.xRot += turn;
            float left = 1 - swing;
            float strike = Mth.sin((1 - left * left * left * left) * Mth.PI);
            float follow = Mth.sin(swing * Mth.PI) * -(model.head.xRot - 0.7f) * 0.75f;
            model.rightArm.xRot -= strike * 1.2f + follow;
            model.rightArm.yRot += turn * 2;
            model.rightArm.zRot += Mth.sin(swing * Mth.PI) * -0.4f;
        }
        if (sneak > 0) {
            model.body.xRot = 0.5f * sneak;
            model.rightArm.xRot += 0.4f * sneak;
            model.leftArm.xRot += 0.4f * sneak;
            model.rightLeg.z += 3.9f * sneak;
            model.leftLeg.z += 3.9f * sneak;
            model.rightLeg.y += 0.2f * sneak;
            model.leftLeg.y += 0.2f * sneak;
            model.head.y += 4.2f * sneak;
            model.body.y += 3.2f * sneak;
            model.rightArm.y += 3.2f * sneak;
            model.leftArm.y += 3.2f * sneak;
        }
        float out = (Mth.cos(age * 0.09f) * 0.05f + 0.05f) * breathing, along = Mth.sin(age * 0.067f) * 0.05f * breathing;
        model.rightArm.zRot += out;
        model.rightArm.xRot += along;
        model.leftArm.zRot -= out;
        model.leftArm.xRot -= along;

        // Body parts first, then the overlays over them, then what the overlays add themselves.
        Map<String, Vector3f> base = new LinkedHashMap<>(bones());
        Map<String, Vector3f> own = new LinkedHashMap<>();
        for (String[] pair : OVERLAYS) {
            Vector3f offset = base.remove(pair[0]);
            if (offset != null) {
                own.put(pair[0], offset);
            }
        }
        BonePoser.offset(parts, base);
        for (String[] pair : OVERLAYS) {
            ModelPart over = parts.get(pair[0]), under = parts.get(pair[1]);
            if (over != null && under != null) {
                over.copyFrom(under);
            }
        }
        BonePoser.offset(parts, own);
        // Neither belongs to renderToBuffer's body: the cape is drawn above, the ears never.
        if (parts.get("ear") != null) {
            parts.get("ear").visible = false;
        }
    }

    @Override
    public CompoundTag save() {
        CompoundTag tag = new CompoundTag();
        tag.putString("type", TYPE);
        if (profile != null) {
            tag.putUUID("profile", profile.getId());
            tag.putString("profile_name", profile.getName());
            // The skin and cape live in the textures property: without it a reloaded player wears the default skin.
            for (com.mojang.authlib.properties.Property property : profile.getProperties().get("textures")) {
                tag.putString("profile_textures", property.value());
                if (property.signature() != null) {
                    tag.putString("profile_textures_signature", property.signature());
                }
                break;
            }
        }
        tag.putFloat("head_yaw", headYaw);
        tag.putFloat("head_pitch", headPitch);
        tag.putFloat("limb_swing", limbSwing);
        tag.putFloat("limb_amount", limbAmount);
        tag.putFloat("sneak", sneak);
        tag.putFloat("swing", swing);
        tag.putFloat("breathing", breathing);
        tag.putFloat("cape_lift", capeLift);
        tag.putString("main_hand", BuiltInRegistries.ITEM.getKey(mainHand.getItem()).toString());
        savePosed(tag);
        return tag;
    }

    public static PlayerElement load(CompoundTag tag) {
        PlayerElement element = new PlayerElement();
        if (tag.hasUUID("profile")) {
            element.profile = new GameProfile(tag.getUUID("profile"), tag.getString("profile_name"));
            if (tag.contains("profile_textures")) {
                element.profile.getProperties().put("textures", new com.mojang.authlib.properties.Property("textures",
                        tag.getString("profile_textures"),
                        tag.contains("profile_textures_signature") ? tag.getString("profile_textures_signature") : null));
            }
        }
        element.headYaw = tag.getFloat("head_yaw");
        element.headPitch = tag.getFloat("head_pitch");
        element.limbSwing = tag.getFloat("limb_swing");
        element.limbAmount = tag.getFloat("limb_amount");
        element.sneak = tag.getFloat("sneak");
        element.swing = tag.getFloat("swing");
        element.breathing = tag.contains("breathing") ? tag.getFloat("breathing") : 1;
        element.capeLift = tag.getFloat("cape_lift");
        ResourceLocation held = ResourceLocation.tryParse(tag.getString("main_hand"));
        element.mainHand = held == null ? ItemStack.EMPTY : new ItemStack(BuiltInRegistries.ITEM.get(held));
        element.loadPosed(tag);
        return element;
    }
}
