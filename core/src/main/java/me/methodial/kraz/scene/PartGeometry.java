package me.methodial.kraz.scene;

import com.mojang.blaze3d.vertex.VertexConsumer;
import net.minecraft.client.renderer.RenderType;

/**
 * Geometry of your own, baked into a {@link ScenePart} next to its blocks and drawn exactly like them: the same
 * layers, lighting, colour grade, shadows and shaded-pipeline masks, with no per-frame cost. Use it for shapes that are
 * not blocks: stylised water and waterfalls, decals, ribbons.
 *
 * <p>{@link #write} runs on a background meshing thread whenever the part's geometry is set (set it again to
 * rebuild), so it must only read data it owns. Vertices are in part coordinates, in the block vertex format
 * ({@code DefaultVertexFormat.BLOCK}: position, colour, uv, light, normal).
 */
@FunctionalInterface
public interface PartGeometry {
    void write(Sink sink);

    /** Where geometry goes. */
    interface Sink {
        /** A chunk render layer ({@code RenderType.solid()}, {@code cutout()}, {@code translucent()}…). */
        VertexConsumer layer(RenderType type);

        /**
         * Water's surface: drawn as translucent water, and, in shaded scenes, as the water mask too (its vertex alpha is
         * how much water there is, so a fall can thin out).
         */
        VertexConsumer water();

        /**
         * Only the mask of {@code material} for shaded scenes (light-emitting surfaces, lava), on top of what was written
         * to a layer. Writes go nowhere when the scene bakes no masks.
         */
        VertexConsumer mask(Material material);
    }

    /** What a mask marks, for the shaded pipeline. */
    enum Material { LAVA, LIGHT }
}
