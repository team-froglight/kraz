package me.methodial.kraz.scene.element;

import com.mojang.blaze3d.vertex.PoseStack;
import com.mojang.math.Axis;
import me.methodial.kraz.anim.Track;
import net.minecraft.client.renderer.texture.OverlayTexture;
import net.minecraft.nbt.CompoundTag;
import net.minecraft.nbt.ListTag;
import net.minecraft.nbt.Tag;
import org.jetbrains.annotations.Nullable;
import org.joml.Vector3f;

import java.util.Collections;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;

/**
 * Base for elements drawn straight from a baked entity model, with no entity behind them. Unlike
 * {@link EntityElement} they need no world, so they work on the title screen. Bones are addressed the same way
 * ({@code bone/<name>}, rotation offsets in degrees), so timeline tracks and the editor treat both alike.
 */
public abstract class PosedElement<S extends PosedElement<S>> extends TransformedElement<S> {
    private float yaw;
    private float squash = 1;
    private float opacity = 1;
    private float pivotHeight;
    private float hurt;
    private final Map<String, Vector3f> bones = new LinkedHashMap<>();
    private final Map<String, Vector3f> moves = new LinkedHashMap<>();
    private final Set<String> knownBones = new LinkedHashSet<>();

    @SuppressWarnings("unchecked")
    private S self() {
        return (S) this;
    }

    public float yaw() {
        return yaw;
    }

    /** Body yaw in degrees, as vanilla counts it; 0 faces +Z. */
    public S setYaw(float degrees) {
        yaw = degrees;
        touch();
        return self();
    }

    public float squash() {
        return squash;
    }

    /** Vertical stretch, keeping the volume: below 1 squashes (a landing), above 1 stretches. */
    public S setSquash(float value) {
        squash = Math.max(0.05f, value);
        touch();
        return self();
    }

    public float opacity() {
        return opacity;
    }

    /** 1 is solid, 0 is not drawn at all. */
    public S setOpacity(float value) {
        opacity = Math.clamp(value, 0f, 1f);
        touch();
        return self();
    }

    public float pivotHeight() {
        return pivotHeight;
    }

    /** Height above {@link #position()} that {@link #rotation()} turns about: half the body's, to tumble in the air. */
    public S setPivotHeight(float blocks) {
        pivotHeight = blocks;
        touch();
        return self();
    }

    public float hurt() {
        return hurt;
    }

    /** Above 0.5 shows vanilla's red hurt flash. */
    public S setHurt(float value) {
        hurt = value;
        touch();
        return self();
    }

    /** Rotation offset in degrees added to one bone of the model. See {@link #boneNames()}. */
    public S setBone(String bone, float xDegrees, float yDegrees, float zDegrees) {
        if (xDegrees == 0 && yDegrees == 0 && zDegrees == 0) {
            bones.remove(bone);
        } else {
            bones.computeIfAbsent(bone, b -> new Vector3f()).set(xDegrees, yDegrees, zDegrees);
        }
        touch();
        return self();
    }

    public Vector3f bone(String bone) {
        Vector3f value = bones.get(bone);
        return value == null ? new Vector3f() : new Vector3f(value);
    }

    /** Moves one bone by an offset in model pixels, y down. */
    public S setMove(String bone, float x, float y, float z) {
        if (x == 0 && y == 0 && z == 0) {
            moves.remove(bone);
        } else {
            moves.computeIfAbsent(bone, b -> new Vector3f()).set(x, y, z);
        }
        touch();
        return self();
    }

    public Vector3f move(String bone) {
        Vector3f value = moves.get(bone);
        return value == null ? new Vector3f() : new Vector3f(value);
    }

    /** Bones moved from their place. */
    public Map<String, Vector3f> moves() {
        return Collections.unmodifiableMap(moves);
    }

    /** Bones with a non-zero offset. */
    public Map<String, Vector3f> bones() {
        return Collections.unmodifiableMap(bones);
    }

    /** Names of the bones the model offers. Known only after it has been drawn once. */
    public Set<String> boneNames() {
        Set<String> all = new LinkedHashSet<>(knownBones);
        all.addAll(bones.keySet());
        return all;
    }

    protected final void learnBones(Set<String> names) {
        knownBones.addAll(names);
    }

    /** Height of the model in blocks, for picking. */
    protected float height() {
        return 1.8f;
    }

    @Override
    public float pickRadius() {
        return height() * 0.5f * scale;
    }

    @Override
    public Vector3f pickCenter(Vector3f dest) {
        return dest.set(position.x, position.y + height() * 0.5f * scale, position.z);
    }

    @Override
    public List<ElementProperty<?>> properties() {
        List<ElementProperty<?>> list = super.properties();
        list.add(new ElementProperty<Float>("yaw", Track.Type.FLOAT, () -> yaw, this::setYaw));
        list.add(new ElementProperty<Float>("squash", Track.Type.FLOAT, () -> squash, this::setSquash));
        list.add(new ElementProperty<Float>("opacity", Track.Type.FLOAT, () -> opacity, this::setOpacity));
        list.add(new ElementProperty<Float>("pivot_height", Track.Type.FLOAT, () -> pivotHeight, this::setPivotHeight));
        list.add(new ElementProperty<Float>("hurt", Track.Type.FLOAT, () -> hurt, this::setHurt));
        addProperties(list);
        for (String bone : boneNames()) {
            list.add(boneProperty(bone));
        }
        return list;
    }

    /** Properties of the subclass, listed before the bones. */
    protected void addProperties(List<ElementProperty<?>> list) {
    }

    @Override
    public @Nullable ElementProperty<?> property(String id) {
        // Bones can be addressed before the model has ever been seen, e.g. while loading a saved animation.
        if (id.startsWith("bone/")) {
            return boneProperty(id.substring(5));
        }
        if (id.startsWith("move/")) {
            String bone = id.substring(5);
            return new ElementProperty<Vector3f>(id, Track.Type.VEC3, () -> move(bone), v -> setMove(bone, v.x, v.y, v.z));
        }
        return super.property(id);
    }

    private ElementProperty<Vector3f> boneProperty(String bone) {
        return new ElementProperty<>("bone/" + bone, Track.Type.VEC3, () -> bone(bone), v -> setBone(bone, v.x, v.y, v.z));
    }

    @Override
    public final void render(Context context) {
        if (opacity <= 0.004f) {
            return;
        }
        PoseStack pose = context.pose();
        pose.pushPose();
        try {
            pose.translate(position.x, position.y + pivotHeight * scale, position.z);
            pose.mulPose(rotation);
            pose.translate(0, -pivotHeight * scale, 0);
            float wide = scale / (float) Math.sqrt(squash);
            pose.scale(wide, scale * squash, wide);
            // Entity models are authored upside down, facing -Z: the transform LivingEntityRenderer applies.
            pose.mulPose(Axis.YP.rotationDegrees(180 - yaw));
            pose.scale(-1, -1, 1);
            float model = modelScale();
            pose.scale(model, model, model);
            pose.translate(0, -1.501f, 0);
            draw(context, light(context), hurt > 0.5f ? OverlayTexture.pack(0, 3) : OverlayTexture.NO_OVERLAY,
                    Math.round(opacity * 255) << 24 | 0xFFFFFF);
        } finally {
            pose.popPose();
        }
    }

    /** Size of the model against its own units, such as the player's 15/16. */
    protected float modelScale() {
        return 1;
    }

    /** Draws the model; the pose stack is in model space. */
    protected abstract void draw(Context context, int light, int overlay, int color);

    protected void savePosed(CompoundTag tag) {
        tag.putFloat("yaw", yaw);
        tag.putFloat("squash", squash);
        tag.putFloat("opacity", opacity);
        tag.putFloat("pivot_height", pivotHeight);
        tag.putFloat("hurt", hurt);
        tag.put("bones", saveOffsets(bones));
        tag.put("moves", saveOffsets(moves));
        saveTransform(tag);
    }

    private static ListTag saveOffsets(Map<String, Vector3f> offsets) {
        ListTag list = new ListTag();
        offsets.forEach((bone, value) -> {
            CompoundTag b = new CompoundTag();
            b.putString("bone", bone);
            b.putFloat("x", value.x);
            b.putFloat("y", value.y);
            b.putFloat("z", value.z);
            list.add(b);
        });
        return list;
    }

    protected void loadPosed(CompoundTag tag) {
        yaw = tag.getFloat("yaw");
        squash = tag.contains("squash") ? tag.getFloat("squash") : 1;
        opacity = tag.contains("opacity") ? tag.getFloat("opacity") : 1;
        pivotHeight = tag.getFloat("pivot_height");
        hurt = tag.getFloat("hurt");
        ListTag list = tag.getList("bones", Tag.TAG_COMPOUND);
        for (int i = 0; i < list.size(); i++) {
            CompoundTag b = list.getCompound(i);
            setBone(b.getString("bone"), b.getFloat("x"), b.getFloat("y"), b.getFloat("z"));
        }
        ListTag moved = tag.getList("moves", Tag.TAG_COMPOUND);
        for (int i = 0; i < moved.size(); i++) {
            CompoundTag b = moved.getCompound(i);
            setMove(b.getString("bone"), b.getFloat("x"), b.getFloat("y"), b.getFloat("z"));
        }
        loadTransform(tag);
    }
}
