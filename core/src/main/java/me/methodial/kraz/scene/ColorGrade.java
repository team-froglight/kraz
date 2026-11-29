package me.methodial.kraz.scene;

/**
 * A colour grade for one {@link ScenePart}'s blocks, applied while drawing (changing it rebuilds nothing): first a
 * wash toward a haze colour that keeps the shading ({@code mist}), then a loss of colour ({@code desaturate}), then
 * a multiplier. Use it to show a part as not yet discovered, ghosted, or in another light.
 *
 * @param desaturate 0 keeps the colours, 1 is fully grey
 * @param mist       how far colours wash toward {@code mistRgb} (scaled by their brightness, so faces keep their shading)
 * @param mistRgb    the haze colour, RGB
 * @param red        multiplier for the red channel after the rest
 * @param green      multiplier for the green channel
 * @param blue       multiplier for the blue channel
 */
public record ColorGrade(float desaturate, float mist, int mistRgb, float red, float green, float blue) {
    /** No change. */
    public static final ColorGrade NONE = new ColorGrade(0, 0, 0xFFFFFF, 1, 1, 1);

    public ColorGrade {
        desaturate = Math.clamp(desaturate, 0f, 1f);
        mist = Math.clamp(mist, 0f, 1f);
    }

    /** Fully grey at {@code brightness}, a little cool, washed {@code mist} toward a pale sky haze. */
    public static ColorGrade undiscovered(float brightness, float mist) {
        return new ColorGrade(1, mist, 0xCCDEF7, 0.94f * brightness, 0.98f * brightness, 1.05f * brightness);
    }

    public boolean isNone() {
        return desaturate == 0 && mist == 0 && red == 1 && green == 1 && blue == 1;
    }
}
