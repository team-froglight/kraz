package me.methodial.kraz.scene.element;

import me.methodial.kraz.KrazClient;
import me.methodial.kraz.render.pose.BonePoser;
import net.minecraft.client.Minecraft;
import net.minecraft.client.model.geom.ModelLayerLocation;
import net.minecraft.client.model.geom.ModelPart;
import net.minecraft.client.renderer.RenderType;
import net.minecraft.nbt.CompoundTag;
import net.minecraft.nbt.ListTag;
import net.minecraft.nbt.Tag;
import net.minecraft.resources.ResourceLocation;
import org.jetbrains.annotations.Nullable;

import java.util.ArrayList;
import java.util.List;
import java.util.Map;

/**
 * Any registered entity model layer with a texture, posed bone by bone and drawn without a world: a mob on the title
 * screen, a statue, a prop. Further layers ({@link #addLayer}, a sheep's fleece) follow the same bones. The model
 * stands in its rest pose; all movement comes from bone offsets.
 */
public final class ModelElement extends PosedElement<ModelElement> {
    public static final String TYPE = "model";

    private record Layer(ModelLayerLocation model, ResourceLocation texture) {
    }

    /** A baked layer with its bones and all its parts, found once per bake instead of every frame. */
    private record Baked(ModelPart root, Map<String, ModelPart> bones, List<ModelPart> all) {
    }

    private final List<Layer> layers = new ArrayList<>();
    private @Nullable List<Baked> baked;
    private int generation = -1;

    private ModelElement() {
    }

    public ModelElement(ModelLayerLocation model, ResourceLocation texture) {
        addLayer(model, texture);
    }

    /** One more model drawn over the first, following the same bones. */
    public ModelElement addLayer(ModelLayerLocation model, ResourceLocation texture) {
        layers.add(new Layer(model, texture));
        baked = null;
        touch();
        return this;
    }

    @Override
    public String kind() {
        return layers.isEmpty() ? "model" : layers.getFirst().model.getModel().getPath();
    }

    @Override
    public void invalidate() {
        baked = null;
    }

    private List<Baked> bake() {
        // Baked layers belong to the resources they were loaded from.
        if (baked == null || generation != KrazClient.resourceGeneration()) {
            generation = KrazClient.resourceGeneration();
            List<Baked> parts = new ArrayList<>();
            for (Layer layer : layers) {
                ModelPart root = Minecraft.getInstance().getEntityModels().bakeLayer(layer.model);
                Map<String, ModelPart> bones = BonePoser.bones(root);
                learnBones(bones.keySet());
                parts.add(new Baked(root, bones, root.getAllParts().toList()));
            }
            baked = parts;
        }
        return baked;
    }

    @Override
    protected void draw(Context context, int light, int overlay, int color) {
        List<Baked> parts = bake();
        boolean solid = opacity() >= 1;
        for (int i = 0; i < parts.size(); i++) {
            Baked layer = parts.get(i);
            ModelPart root = layer.root();
            for (ModelPart part : layer.all()) {
                part.resetPose();
            }
            Map<String, ModelPart> bones = layer.bones();
            BonePoser.offset(bones, bones());
            BonePoser.move(bones, moves());
            ResourceLocation texture = layers.get(i).texture;
            RenderType type = solid ? RenderType.entityCutoutNoCull(texture) : RenderType.entityTranslucent(texture);
            root.render(context.pose(), context.buffers().getBuffer(type), light, overlay, color);
        }
    }

    @Override
    public CompoundTag save() {
        CompoundTag tag = new CompoundTag();
        tag.putString("type", TYPE);
        ListTag list = new ListTag();
        for (Layer layer : layers) {
            CompoundTag l = new CompoundTag();
            l.putString("model", layer.model.getModel().toString());
            l.putString("layer", layer.model.getLayer());
            l.putString("texture", layer.texture.toString());
            list.add(l);
        }
        tag.put("layers", list);
        savePosed(tag);
        return tag;
    }

    public static ModelElement load(CompoundTag tag) {
        ModelElement element = new ModelElement();
        ListTag list = tag.getList("layers", Tag.TAG_COMPOUND);
        for (int i = 0; i < list.size(); i++) {
            CompoundTag l = list.getCompound(i);
            ResourceLocation model = ResourceLocation.tryParse(l.getString("model"));
            ResourceLocation texture = ResourceLocation.tryParse(l.getString("texture"));
            if (model != null && texture != null) {
                element.addLayer(new ModelLayerLocation(model, l.getString("layer")), texture);
            }
        }
        element.loadPosed(tag);
        return element;
    }
}
