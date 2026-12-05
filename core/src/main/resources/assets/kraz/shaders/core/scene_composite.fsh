#version 150

// The scene's lighting pass, done after the fact from the camera's colour and depth: world
// positions and normals rebuilt from depth, the sun's shadow map sampled soft, ambient occlusion,
// the overworld sky with the sun's texture and Unbound's volumetric clouds, haze, and light shafts through
// the shadow map. Out comes linear light, brighter than white where it should be, for the bloom
// and the tonemap. The sky, its time-of-day factors and the light and ambient colours are
// Complementary Unbound's (clear weather), as are the shadow filter's sample pattern.

uniform sampler2D Sampler0;   // scene colour, as vanilla drew it
uniform sampler2D Sampler1;   // scene depth
uniform sampler2D Sampler2;   // shadow map depth, from the sun (or the moon)
uniform sampler2D Sampler3;   // Complementary's noise.png, for the clouds
uniform sampler2D Sampler4;   // the sun's picture
uniform sampler2D Sampler5;   // the moon's phases, 4 by 2, as vanilla's moon_phases.png
uniform sampler2D Sampler6;   // point lights: per row, position and range, then colour
uniform sampler2D Sampler7;   // materials: red where water, green where lava, blue where light-emitting
uniform sampler2D Sampler8;   // the clouds, from the half-size pass (Mode 1)
uniform sampler2D Sampler9;   // the light shafts, from the half-size pass (Mode 2)

uniform mat4 InvViewProj;
uniform mat4 ShadowMat;
uniform vec3 CameraPos;
uniform vec3 SunDir;
uniform vec3 SkyColor;
uniform vec2 ScreenSize;
uniform float Time;
uniform float SunSize;
uniform float ShaftStrength;  // how much of the light shafts shows
uniform float RoundSun;       // 1 for Unbound's round sun and moon, 0 for the pictures
uniform float CloudHeight;
uniform vec2 Fog;             // haze start, end (blocks)
uniform vec2 ShadowInfo;      // shadow map size (texels), its depth range (blocks)
uniform mat4 SkyInvViewProj;  // the sky's look, a perspective one even when the scene's is orthographic
uniform float AoScale;        // half a block in pixels: at the camera (orthographic) or over distance (perspective)
uniform float Ortho;          // 1 for an orthographic camera
uniform vec3 ShadowCenter;    // the middle of the shadowed world, where light shafts are worth marching
uniform float MoonPhase;      // 0 full .. 4 new .. 7
uniform float LightCount;
uniform float CloudScale;     // above 1: smaller clouds, for a little world
uniform float CloudSea;       // above 0: Kraz's sea of clouds instead, its shapes this many times the usual size
uniform float Mode;           // 1 only the clouds, 2 only the light shafts (each at half size), 0 the lighting with both

in vec2 uv;
out vec4 fragColor;

// ------------------------------------------------------------------ helpers

float pow2(float x) { return x * x; }
float max0(float x) { return max(x, 0.0); }
float clamp01(float x) { return clamp(x, 0.0, 1.0); }
float sqrt1(float x) { return x * (2.0 - x); }
float sqrt2(float x) { x = 1.0 - x; x *= x; x *= x; return 1.0 - x; }
float sqrt3(float x) { x = 1.0 - x; x *= x; x *= x; x *= x; return 1.0 - x; }
float smoothstep1(float x) { return x * x * (3.0 - 2.0 * x); }
float GetLuminance(vec3 c) { return dot(c, vec3(0.299, 0.587, 0.114)); }
// Unbound builds its picture in gamma space and turns the whole of it linear at once (composite1.glsl)
vec3 toLinear(vec3 c) { return pow(max(c, vec3(0.0)), vec3(2.2)); }
float ign(vec2 p) { return fract(52.9829189 * fract(0.06711056 * p.x + 0.00583715 * p.y)); }

// ------------------------------------------------------------------ time of day

float SdotU, sunFactor, sunVisibility, sunVisibility2, shadowTime;
float noonFactor, invNoonFactor, invNoonFactor2, nightFactor;
vec3 lightDir;

void timeOfDay() {
    SdotU = SunDir.y;
    sunFactor = SdotU < 0.0 ? clamp(SdotU + 0.375, 0.0, 0.75) / 0.75 : clamp(SdotU + 0.03125, 0.0, 0.0625) / 0.0625;
    sunVisibility = clamp(SdotU + 0.0625, 0.0, 0.125) / 0.125;
    sunVisibility2 = sunVisibility * sunVisibility;
    shadowTime = pow2(abs(sunVisibility - 0.5) * 2.0);
    noonFactor = sqrt(max(SdotU, 0.0));
    invNoonFactor = 1.0 - noonFactor;
    invNoonFactor2 = invNoonFactor * invNoonFactor;
    nightFactor = max(-SdotU, 0.0);
    lightDir = SdotU >= 0.0 ? SunDir : -SunDir;   // the moon lights the night
}

// ------------------------------------------------------------------ colours (skyColors.glsl, lightAndAmbientColors.glsl)

vec3 dayUpSkyColor, dayMiddleSkyColor, dayDownSkyColor, sunsetDownSkyColorP;
vec3 nightUpSkyColor, nightMiddleSkyColor, nightDownSkyColor;
vec3 lightColor, ambientColor, shaftColor;

void colors() {
    vec3 skyColorM = sqrt(SkyColor);
    vec3 noonUpSkyColor = pow(skyColorM, vec3(2.9)) * vec3(0.85, 0.92, 0.81);
    vec3 noonMiddleSkyColor = skyColorM * vec3(1.4, 1.3, 1.3) + noonUpSkyColor * 0.25;
    vec3 noonDownSkyColor = skyColorM * vec3(0.9) + noonUpSkyColor * 0.25;
    vec3 sunsetUpSkyColor = SkyColor * vec3(0.72, 0.522, 0.47);
    vec3 sunsetMiddleSkyColor = SkyColor * vec3(1.8, 1.3, 1.2);
    sunsetDownSkyColorP = vec3(1.45, 0.86, 0.5);
    vec3 sunsetDownSkyColor = sunsetDownSkyColorP * 0.5 + 0.25 * sunsetMiddleSkyColor;
    dayUpSkyColor = mix(noonUpSkyColor, sunsetUpSkyColor, invNoonFactor2);
    dayMiddleSkyColor = mix(noonMiddleSkyColor, sunsetMiddleSkyColor, invNoonFactor2);
    dayDownSkyColor = mix(noonDownSkyColor, sunsetDownSkyColor, invNoonFactor2);
    vec3 nightColFactor = 0.9 * vec3(0.07, 0.14, 0.24) + SkyColor;
    nightUpSkyColor = pow(nightColFactor, vec3(0.90)) * 0.45;
    nightMiddleSkyColor = sqrt(nightUpSkyColor) * 0.65;
    nightDownSkyColor = nightMiddleSkyColor * vec3(0.82, 0.82, 0.88);

    const float vsBrightness = 0.5;
    vec3 noonLight = vec3(0.65, 0.55, 0.375) * 2.05;
    vec3 noonAmbient = pow(SkyColor, vec3(0.75)) * 0.85;
    vec3 sunsetLight = pow(vec3(0.64, 0.45, 0.3), vec3(1.5 + invNoonFactor)) * 5.0;
    vec3 sunsetAmbient = noonAmbient * vec3(1.21, 0.92, 0.76) * 0.95;
    vec3 nightLight = 0.9 * vec3(0.15, 0.14, 0.20) * (0.4 + vsBrightness * 0.4);
    vec3 nightAmbient = 0.9 * vec3(0.09, 0.12, 0.17) * (1.55 + vsBrightness * 0.77);
    lightColor = mix(nightLight, mix(sunsetLight, noonLight, noonFactor), sunVisibility2);
    ambientColor = mix(nightAmbient, mix(sunsetAmbient, noonAmbient, noonFactor), sunVisibility2);

    vec3 noonShaft = vec3(0.4, 0.75, 1.3);
    vec3 sunsetShaft = pow(vec3(0.62, 0.39, 0.24), vec3(1.5 + invNoonFactor)) * 6.8;
    vec3 nightShaft = vec3(0.08, 0.12, 0.23);
    shaftColor = mix(nightShaft, mix(sunsetShaft, noonShaft, noonFactor * noonFactor), sunVisibility2);
}

// ------------------------------------------------------------------ the sky (sky.glsl, GetSky)

vec3 GetSky(float VdotU, float VdotS, float dither, bool doGlare, bool doGround) {
    float nightFactorSqrt2 = sqrt2(nightFactor);
    float nightFactorM = sqrt2(nightFactorSqrt2) * 0.4;
    float VdotSM1 = pow2(max(VdotS, 0.0));
    float VdotSM2 = pow2(VdotSM1);
    float VdotSM3 = pow2(pow2(max(-VdotS, 0.0)));
    float VdotSML = sunVisibility > 0.5 ? VdotS : -VdotS;
    float VdotUmax0 = max(VdotU, 0.0);

    vec3 upColor = mix(nightUpSkyColor * (1.5 - 0.5 * nightFactorSqrt2 + nightFactorM * VdotSM3 * 1.5), dayUpSkyColor, sunFactor);
    vec3 middleColor = mix(nightMiddleSkyColor * (3.0 - 2.0 * nightFactorSqrt2), dayMiddleSkyColor * (1.0 + VdotSM2 * 0.3), sunFactor);
    vec3 downColor = mix(nightDownSkyColor, dayDownSkyColor, (sunFactor + sunVisibility) * 0.5);

    float VdotUM1 = pow2(1.0 - VdotUmax0);
    VdotUM1 = pow(VdotUM1, (1.0 - VdotSM2 * 0.4) * 1.15);
    vec3 finalSky = mix(upColor, middleColor, VdotUM1);

    float VdotUM2 = pow2(1.0 - abs(VdotU));
    VdotUM2 = VdotUM2 * VdotUM2 * (3.0 - 2.0 * VdotUM2);
    VdotUM2 *= (0.7 - nightFactorM + VdotSM1 * (0.3 + nightFactorM)) * invNoonFactor * sunFactor;
    finalSky = mix(finalSky, sunsetDownSkyColorP * (1.0 + VdotSM1 * 0.3), VdotUM2);

    float VdotUM3 = min(max0(-VdotU + 0.08) / 0.35, 1.0);
    VdotUM3 = smoothstep1(VdotUM3);
    vec3 scatteredGroundMixer = vec3(VdotUM3 * VdotUM3, sqrt1(VdotUM3), sqrt3(VdotUM3));
    scatteredGroundMixer = mix(vec3(VdotUM3), scatteredGroundMixer, 0.75);
    finalSky = mix(finalSky, downColor, scatteredGroundMixer);

    if (doGround) finalSky *= smoothstep1(pow2(1.0 + min(VdotU, 0.0)));

    if (doGlare && 0.0 < VdotSML) {
        float glareScatter = 3.0 * (2.0 - clamp01(VdotS * 1000.0));
        float VdotSM4 = pow(abs(VdotS), glareScatter);
        float visfactor = 0.075;
        float glare = visfactor / (1.0 - (1.0 - visfactor) * VdotSM4) - visfactor;
        glare *= 0.7;
        vec3 glareColor = mix(vec3(0.38, 0.4, 0.5) * 0.3, vec3(1.5, 0.7, 0.3) + vec3(0.0, 0.5, 0.5) * noonFactor, sunVisibility);
        finalSky += glareColor * glare * shadowTime;
    }

    return max(finalSky + (dither - 0.5) / 128.0, vec3(0.0));
}

// ------------------------------------------------------------------ the sun

/** A billboard of {@code size} (half-width, as a tangent) facing back along {@code dir}: where {@code V} lands on it, 0..1, or -1. */
vec2 onBillboard(vec3 V, vec3 dir, float size) {
    float facing = dot(V, dir);
    if (facing <= 0.0) return vec2(-1.0);
    vec3 side = normalize(cross(dir, abs(dir.y) > 0.99 ? vec3(0.0, 0.0, 1.0) : vec3(0.0, 1.0, 0.0)));
    vec3 lift = cross(side, dir);
    vec2 q = vec2(dot(V, side), dot(V, lift)) / facing / size * 0.5 + 0.5;
    return any(lessThan(q, vec2(0.0))) || any(greaterThan(q, vec2(1.0))) ? vec2(-1.0) : q;
}

/** The moon, opposite the sun: its phase's cell of the sheet, added on, two thirds the sun's size as vanilla's is. */
vec3 moonDisk(vec3 V) {
    vec2 q = onBillboard(V, -SunDir, SunSize * 0.667);
    if (q.x < 0.0) return vec3(0.0);
    float phase = floor(MoonPhase + 0.5);
    vec2 cell = vec2(mod(phase, 4.0), floor(phase / 4.0));
    vec3 c = texture(Sampler5, (cell + vec2(q.x, 1.0 - q.y)) / vec2(4.0, 2.0)).rgb;
    return c * pow(1.6 * (1.0 - 0.85 * sunVisibility), 1.0 / 2.2);
}

// ------------------------------------------------------------------ stars (stars.glsl, NIGHT_STAR_AMOUNT 2)

float GetStarNoise(vec2 pos) { return fract(sin(dot(pos, vec2(12.9898, 4.1414))) * 43758.54953); }

vec3 GetStars(vec3 V, float VdotU, float VdotS) {
    if (VdotU < 0.0) return vec3(0.0);
    vec3 starCoord3 = V / (V.y + length(V.xz) * 0.5);
    vec2 starCoord = starCoord3.xz + vec2(0.006 * Time / 72.0, 0.0);
    starCoord *= 0.2;
    starCoord = floor(starCoord * 1024.0) / 1024.0;
    float star = GetStarNoise(starCoord) * GetStarNoise(starCoord + 0.1) * GetStarNoise(starCoord + 0.23);
    star = max0(star - 0.7);
    star *= star;
    star *= min(VdotU * 3.0, 1.0) * max0(1.0 - pow(abs(VdotS) * 1.002, 100.0));
    star *= pow2(pow2(invNoonFactor2)) * (1.0 - 0.5 * sunVisibility);
    return 40.0 * star * vec3(0.38, 0.4, 0.5);
}

vec3 sunDisk(vec3 V) {
    vec2 q = onBillboard(V, SunDir, SunSize);
    if (q.x < 0.0) return vec3(0.0);
    vec3 c = texture(Sampler4, vec2(q.x, 1.0 - q.y)).rgb;
    return c * pow(4.0 * sunVisibility, 1.0 / 2.2);
}

// ------------------------------------------------------------------ the round sun and moon (gbuffers_skybasic.glsl, SUN_MOON_STYLE 2)

float GetHorizonFactor(float XdotU) {
    float horizon = clamp((XdotU + 0.1) * 10.0, 0.0, 1.0);
    horizon *= horizon;
    return horizon * horizon * (3.0 - 2.0 * horizon);
}

vec3 roundSunMoon(vec3 col, vec3 V, float VdotS) {
    const float size1 = 0.9975, size2 = 400.0;
    if (abs(VdotS) <= size1) return col;
    float mixer = sqrt1(clamp01(size2 * (abs(VdotS) - size1)));
    if (VdotS > 0.0) {
        return mix(col, vec3(0.9, 0.5, 0.3) * 25.0, pow2(mixer) * GetHorizonFactor(SdotU));
    }
    mixer = max0(mixer - 0.25) * 1.33333 * GetHorizonFactor(-SdotU);
    vec2 coord = (V / (abs(V.y) + length(V.xz))).xz * 0.1 + 0.617;
    float noise = texture(Sampler3, coord).g + texture(Sampler3, coord * 2.5).g * 0.7 + texture(Sampler3, coord * 5.0).g * 0.5;
    vec3 moon = vec3(0.38, 0.4, 0.5) * (1.2 - (0.2 + 0.2 * sqrt1(clamp01(nightFactor))) * max0(noise - 0.75) * 1.7);
    float phase = floor(MoonPhase + 0.5);
    if (phase < 0.5) return mix(col, moon * 4.0, mixer);
    // the shadow across the disc: the same direction turned a little along the sun's path, either way by phase
    float turn = abs(phase - 4.0) < 0.5 ? 0.0 : (phase > 4.0 ? -0.0055 : 0.0055) * 6.2831853;
    vec3 side = normalize(cross(SunDir, vec3(0.0, 0.0, 1.0)) + vec3(1e-5, 0.0, 0.0));
    float across = dot(V, normalize(SunDir + side * tan(turn)));
    mixer *= pow2(1.0 - min(pow(abs(across), 750.0) * 2.45, 1.0));
    return mix(col, moon * (abs(phase - 4.0) < 0.5 ? 10.0 : 8.5), mixer);
}

// ------------------------------------------------------------------ clouds (Unbound's volumetric clouds)

float min1(float x) { return min(x, 1.0); }
float pow1_5(float x) { return x * sqrt(x); }

/** commonFunctions.glsl's Noise3D: two slices of the 2D noise, offset per z, blended. */
float Noise3D(vec3 p) {
    p.z = fract(p.z) * 128.0;
    float iz = floor(p.z), fz = fract(p.z);
    vec2 aOff = vec2(23.0, 29.0) * iz / 128.0;
    vec2 bOff = vec2(23.0, 29.0) * (iz + 1.0) / 128.0;
    return mix(texture(Sampler3, p.xy + aOff).r, texture(Sampler3, p.xy + bOff).r, fz);
}

const float cloudStretch = 16.0;           // CLOUD_QUALITY 2
const float cloudTallness = cloudStretch * 2.0;
const float cloudNarrowness = 0.00012;

float GetCloudNoise(vec3 tracePos, float cloudAltitude, float cloudPlayerPosY) {
    vec3 tracePosM = tracePos * cloudNarrowness;
    float wind = 0.0006 * Time;
    float noise = 0.0, currentPersist = 1.0, total = 0.0;
    const int sampleCount = 4;
    const float persistance = 0.5;
    float noiseMult = 1.14;
    for (int i = 0; i < sampleCount; i++) {
        noise += Noise3D(tracePosM - vec3(0.0, 0.0, wind)) * currentPersist;
        total += currentPersist;
        tracePosM *= 3.0;
        wind *= 0.5;
        currentPersist *= persistance;
    }
    noise = pow2(noise / total);
    noiseMult *= 0.8 + 0.1 * clamp01(-cloudPlayerPosY / cloudTallness);
    noise *= noiseMult;
    float threshold = clamp(abs(cloudAltitude - tracePos.y) / cloudStretch, 0.001, 0.999);
    threshold = pow2(pow2(pow2(threshold)));
    return noise - (threshold * 0.2 + 0.25);
}

vec4 GetVolumetricClouds(float cloudAltitude, vec3 nPlayerPos, float VdotS, float VdotU, float dither, vec3 cameraPos) {
    const float distanceThreshold = 4000.0;
    vec4 volumetricClouds = vec4(0.0);
    float higherPlaneAltitude = cloudAltitude + cloudStretch;
    float lowerPlaneAltitude = cloudAltitude - cloudStretch;
    float lowerPlaneDistance = (lowerPlaneAltitude - cameraPos.y) / nPlayerPos.y;
    float higherPlaneDistance = (higherPlaneAltitude - cameraPos.y) / nPlayerPos.y;
    float minPlaneDistance = max(min(lowerPlaneDistance, higherPlaneDistance), 0.0);
    float maxPlaneDistance = max(lowerPlaneDistance, higherPlaneDistance);
    if (maxPlaneDistance < 0.0) return vec4(0.0);
    float planeDistanceDif = maxPlaneDistance - minPlaneDistance;

    vec3 cloudAmbientColor = ambientColor * (sunVisibility2 * (0.55 + vec3(0.2, 0.1, 0.0) * noonFactor) + 0.35);
    vec3 cloudLightColor = lightColor * (1.3 + vec3(0.1, -0.1, -0.3) * noonFactor);

    const float stepMult = 16.0;   // half Unbound's, and each step half as dense: fewer steps show up close
    int sampleCount = min(int(planeDistanceDif / stepMult + dither + 1.0), 64);
    vec3 traceAdd = nPlayerPos * stepMult;
    vec3 tracePos = cameraPos + minPlaneDistance * nPlayerPos;
    tracePos += traceAdd * dither;
    tracePos.y -= traceAdd.y;

    float VdotSM1 = max0(sunVisibility > 0.5 ? VdotS : -VdotS);
    float VdotSM2 = pow2(VdotSM1) * abs(sunVisibility - 0.5) * 2.0;
    float VdotSM3 = VdotSM2 * 2.5;
    float VdotSM4 = pow(VdotSM1, 100.0) * sunVisibility;
    vec3 cloudSkyColor = GetSky(VdotU, VdotS, dither, true, false);

    for (int i = 0; i < sampleCount; i++) {
        tracePos += traceAdd;
        if (abs(tracePos.y - cloudAltitude) > cloudStretch) break;
        vec3 cloudPlayerPos = tracePos - cameraPos;
        float lTracePosXZ = length(cloudPlayerPos.xz);
        if (lTracePosXZ > distanceThreshold) break;

        float cloudNoise = GetCloudNoise(tracePos, cloudAltitude, cloudPlayerPos.y);
        if (cloudNoise > 0.00001) {
            float opacityFactor = min1(cloudNoise * 8.0);
            float cloudShading = 1.0 - (higherPlaneAltitude - tracePos.y) / cloudTallness;
            cloudShading *= 1.0 + 0.2 * VdotSM3 * (1.0 - opacityFactor) + VdotSM4;
            vec3 colorSample = cloudAmbientColor * (0.4 + 0.6 * cloudShading) + cloudLightColor * cloudShading;
            float distanceRatio = (distanceThreshold - lTracePosXZ) / distanceThreshold;
            float cloudDistanceFactor = clamp(distanceRatio, 0.0, 0.8) * 1.25;
            float cloudFogFactor = pow2(pow1_5(clamp(distanceRatio, 0.0, 1.0))) * 0.69;
            colorSample = mix(cloudSkyColor, colorSample, cloudFogFactor * 0.69);
            volumetricClouds.rgb = mix(volumetricClouds.rgb, colorSample, 1.0 - min1(volumetricClouds.a));
            volumetricClouds.a += 0.5 * opacityFactor * pow(cloudDistanceFactor, 0.5 + 10.0 * pow(abs(VdotSM1), 90.0));
            if (volumetricClouds.a > 0.9) {
                volumetricClouds.a = 1.0;
                break;
            }
        }
    }
    return volumetricClouds;
}

// ------------------------------------------------------------------ a sea of clouds (Kraz's own: heaped, lit and shadowed by the sun)

/** Smooth value noise, one cell per unit, out of the noise picture. */
float seaNoise(vec3 p) {
    vec3 i = floor(p), f = p - i;
    f = f * f * (3.0 - 2.0 * f);
    vec2 at = i.xy + f.xy + 0.5;
    float a = texture(Sampler3, (at + vec2(37.0, 17.0) * i.z) / 128.0).r;
    float b = texture(Sampler3, (at + vec2(37.0, 17.0) * (i.z + 1.0)) / 128.0).r;
    return mix(a, b, f.z);
}

/** The same, flat: one look at the picture. */
float seaNoise2(vec2 p) {
    vec2 i = floor(p), f = p - i;
    return texture(Sampler3, (i + f * f * (3.0 - 2.0 * f) + 0.5) / 128.0).r;
}

float seaBillow(vec3 p) { return 1.0 - abs(seaNoise(p) * 2.0 - 1.0); }

/** Bottom and top of the layer. */
vec2 seaLayer() { return vec2(CloudHeight - 7.0, CloudHeight + 8.0); }

/**
 * How much cloud there is at a point: 1 dense, 0 none, and below 0 how far above it all this is (in layers). Far off the
 * small shapes are left out: [detail] counts the heaps' layers, the last of them by its fraction, so they fade out as the
 * camera draws away instead of all at once (a step in how bright the sea was, at each of a few distances).
 */
float seaDensity(vec3 p, float detail) {
    vec2 layer = seaLayer();
    float h = (p.y - layer.x) / (layer.y - layer.x);
    if (h < 0.0) return 1.0;
    vec3 q = (p + vec3(0.45, 0.0, 0.2) * Time) / CloudSea;
    float cover = seaNoise2(q.xz / 46.0 + 3.5) * 0.62 + seaNoise2(q.xz / 19.0 + 49.5) * 0.38;
    float top = mix(0.28, 0.98, smoothstep(0.26, 0.74, cover));
    float body = (top - h) * 1.5;
    if (body < -0.8) return (body + 0.7) / 1.5;
    // heaps on heaps, each rounded off
    // a layer left out counts as its average, so taking it away changes the shapes but not how much cloud there is
    float heap = seaBillow(q / 10.0) * 0.5;
    float w = clamp(detail - 1.0, 0.0, 1.0);
    if (w > 0.0) heap += mix(0.5, seaBillow(q / 4.3 + 7.0), w) * 0.3; else heap += 0.15;
    w = clamp(detail - 2.0, 0.0, 1.0);
    if (w > 0.0) heap += mix(0.5, seaBillow(q / 1.9 + 13.0), w) * 0.17; else heap += 0.085;
    w = clamp(detail - 3.0, 0.0, 1.0);
    if (w > 0.0) heap += mix(0.5, seaBillow(q / 0.85 + 23.0), w) * 0.1; else heap += 0.05;
    w = clamp(detail - 4.0, 0.0, 1.0);
    if (w > 0.0) heap += mix(0.5, seaNoise(q / 0.4 + 31.0), w) * 0.07; else heap += 0.035;
    return clamp((body + (heap - 0.58) * 1.45) * 4.0, 0.0, 1.0);
}

vec4 seaOfClouds(vec3 ro, vec3 rd, float dither) {
    const float reach = 620.0;
    vec2 layer = seaLayer();
    float VdotS = dot(rd, SunDir);
    if (rd.y > -0.0005) return vec4(GetSky(rd.y, VdotS, dither, true, false), 0.0);
    float t = max((layer.y - ro.y) / rd.y, 0.0);
    // where the ray comes into the clouds: the haze is counted from there, not from the camera, so coming closer or
    // drawing away (a zoom) leaves their colour as it is; only far towards the horizon do they give way to the sky
    float entry = t;
    float end = (layer.x - ro.y) / rd.y;
    // far off the sea becomes the sky it meets
    vec3 far = GetSky(max(rd.y, -0.02), VdotS, dither, true, false);
    if (t > reach) return vec4(far, 1.0);

    // towards the light, but never so level that everything lies in shadow
    vec3 toLight = normalize(vec3(lightDir.x, max(lightDir.y, 0.3), lightDir.z));
    vec3 high = GetSky(0.9, -0.2, 0.5, false, false);
    vec3 ambientHigh = mix(ambientColor, high, 0.45) * 0.7, ambientLow = mix(ambientColor, high, 0.7) * 0.64;
    float ahead = max0(sunVisibility > 0.5 ? VdotS : -VdotS);
    vec3 sun = lightColor * (1.0 + 0.6 * pow(ahead, 5.0)) * 0.92;
    float silver = pow(ahead, 14.0);

    vec3 col = vec3(0.0);
    float through = 1.0, depth = 0.0, seen = 0.0;
    float stepLength = max(0.5, t * 0.012);
    t += stepLength * dither;
    for (int i = 0; i < 72; i++) {
        vec3 p = ro + rd * t;
        float d = seaDensity(p, clamp(6.0 - log2(max(t, 1.0) / 17.0), 2.0, 5.0));
        if (d > 0.003) {
            // how much cloud lies between here and the light
            float shade = 0.0;
            shade += max0(seaDensity(p + toLight * 1.0, 3.0)) * 1.1;
            if (through > 0.12) {
                shade += max0(seaDensity(p + toLight * 3.2, 2.0)) * 2.2;
                shade += max0(seaDensity(p + toLight * 7.0, 1.0)) * 3.6;
            } else shade *= 2.0;
            float lit = exp(-shade * 0.95) * 0.85 + exp(-shade * 0.2) * 0.15;
            float h = clamp((p.y - layer.x) / (layer.y - layer.x), 0.0, 1.0);
            // thin edges let the sun through
            float edge = 1.0 - d;
            vec3 c = mix(ambientLow, ambientHigh, smoothstep(0.0, 0.85, h)) + sun * lit * (0.75 + silver * edge * 1.4);
            float a = 1.0 - exp(-d * stepLength * 1.5);
            col += c * a * through;
            depth += t * a * through;
            seen += a * through;
            through *= 1.0 - a;
            if (through < 0.04) break;
        }
        // well above the heaps there is nothing to miss
        stepLength = max(max(0.5, t * 0.012) * (d > 0.003 ? 1.0 : 1.3), -d * (layer.y - layer.x) * 0.8);
        t += stepLength;
        if (t > end || t > reach) break;
    }
    // below there is only more cloud, in shade
    col += mix(ambientLow, far * 0.8, 0.45) * through;
    depth += min(t, reach) * through;
    float haze = max(1.0 - exp(-pow(max(depth - entry, 0.0) / 260.0, 1.5)), smoothstep(reach * 0.45, reach, entry));
    return vec4(mix(col, far, haze), 1.0);
}

// ------------------------------------------------------------------ positions and normals

vec3 worldAt(vec2 p, float depth) {
    vec4 w = InvViewProj * vec4(vec3(p, depth) * 2.0 - 1.0, 1.0);
    return w.xyz / w.w;
}

/** From the depth around the pixel, taking each axis's nearer neighbour so edges stay sharp. */
vec3 normalAt(vec2 p, float d, vec3 pos) {
    vec2 px = 1.0 / ScreenSize;
    float dr = texture(Sampler1, p + vec2(px.x, 0.0)).r, dl = texture(Sampler1, p - vec2(px.x, 0.0)).r;
    float du = texture(Sampler1, p + vec2(0.0, px.y)).r, dd = texture(Sampler1, p - vec2(0.0, px.y)).r;
    vec3 dx = abs(dr - d) < abs(dl - d) ? worldAt(p + vec2(px.x, 0.0), dr) - pos : pos - worldAt(p - vec2(px.x, 0.0), dl);
    vec3 dy = abs(du - d) < abs(dd - d) ? worldAt(p + vec2(0.0, px.y), du) - pos : pos - worldAt(p - vec2(0.0, px.y), dd);
    vec3 n = normalize(cross(dx, dy));
    return dot(n, CameraPos - pos) < 0.0 ? -n : n;
}

// ------------------------------------------------------------------ shadows (shadowSampling.glsl's pattern)

vec3 shadowCoord(vec3 world) {
    vec4 s = ShadowMat * vec4(world, 1.0);
    return s.xyz / s.w * 0.5 + 0.5;
}

bool inShadowMap(vec3 sp) { return all(greaterThan(sp, vec3(0.0))) && all(lessThan(sp, vec3(1.0))); }

vec2 offsetDist(float x, int s) {
    float n = fract(x * 2.427) * 3.1415;
    return vec2(cos(n), sin(n)) * 1.4 * x / float(s);
}

float sunShadow(vec3 pos, vec3 n, float NdotL) {
    vec3 sp = shadowCoord(pos + n * 0.03);
    if (!inShadowMap(sp)) return 1.0;
    float bias = (0.02 + 0.06 * (1.0 - NdotL)) / ShadowInfo.y;
    float noise = ign(gl_FragCoord.xy);
    float radius = 1.3875 / ShadowInfo.x;
    const int SAMPLES = 6;
    float lit = 0.0;
    for (int i = 0; i < SAMPLES; i++) {
        vec2 o = offsetDist(noise + float(i), SAMPLES) * radius;
        lit += step(sp.z - bias, texture(Sampler2, sp.xy + o).r);
        lit += step(sp.z - bias, texture(Sampler2, sp.xy - o).r);
    }
    return lit / float(SAMPLES * 2);
}

// ------------------------------------------------------------------ ambient occlusion

float occlusion(vec3 pos, vec3 n, float dist) {
    float radius = clamp(Ortho > 0.5 ? AoScale : AoScale / max(dist, 0.1), 2.0, 48.0);
    float noise = ign(gl_FragCoord.xy + 17.0) * 6.2831853;
    float occ = 0.0;
    const int SAMPLES = 8;
    for (int i = 0; i < SAMPLES; i++) {
        float a = noise + float(i) * 2.3999632;
        float r = sqrt((float(i) + 0.5) / float(SAMPLES)) * radius;
        vec2 q = uv + vec2(cos(a), sin(a)) * r / ScreenSize;
        float sd = texture(Sampler1, q).r;
        if (sd >= 1.0) continue;
        vec3 d = worldAt(q, sd) - pos;
        float l = length(d);
        if (l < 1e-4) continue;
        occ += max0(dot(n, d / l) - 0.15) * (1.0 - smoothstep(0.25, 0.75, l));
    }
    return clamp01(1.0 - occ / float(SAMPLES) * 1.6);
}

// ------------------------------------------------------------------ block light

/** Light from lanterns, lava and the like: each point's colour, falling off over its range, wrapped softly round corners. */
vec3 blockLight(vec3 pos, vec3 n) {
    vec3 sum = vec3(0.0);
    int count = int(LightCount);
    for (int i = 0; i < 128; i++) {
        if (i >= count) break;
        vec4 at = texelFetch(Sampler6, ivec2(0, i), 0);
        vec3 d = at.xyz - pos;
        float dist = length(d);
        if (dist >= at.w) continue;
        float falloff = 1.0 - dist / at.w;
        falloff *= falloff;
        float wrap = dist < 1e-3 ? 1.0 : max0(dot(n, d / dist)) * 0.6 + 0.4;
        sum += texelFetch(Sampler6, ivec2(1, i), 0).rgb * falloff * wrap;
    }
    // as a lightmap does: lights side by side brighten towards a ceiling, never piling up into daylight
    return sum / (1.0 + dot(sum, vec3(0.333)));
}

// ------------------------------------------------------------------ light shafts

/** Light scattered toward the eye along the ray, wherever the shadow map says the sun gets in. */
vec3 shafts(vec3 V, float dist, float VdotL) {
    const int STEPS = 10;
    // the stretch of the ray through the shadowed world: up to the surface, or past the middle for the sky
    float reach = ShadowInfo.y * 0.5;
    float end = min(dist, dot(ShadowCenter - CameraPos, V) + reach * 0.5);
    float begin = max(0.0, end - reach);
    float noise = ign(gl_FragCoord.xy + 31.0);
    float lit = 0.0;
    for (int i = 0; i < STEPS; i++) {
        vec3 p = CameraPos + V * (begin + (float(i) + noise) / float(STEPS) * (end - begin));
        vec3 sp = shadowCoord(p);
        if (!inShadowMap(sp)) continue;
        vec2 edge = min(sp.xy, 1.0 - sp.xy);
        float w = smoothstep(0.0, 0.2, min(edge.x, edge.y));
        lit += w * step(sp.z, texture(Sampler2, sp.xy).r);
    }
    lit /= float(STEPS);
    float g = 0.65;
    float phase = (1.0 - g * g) / pow(1.0 + g * g - 2.0 * g * VdotL, 1.5) * 0.01;
    return shaftColor * lit * phase * ((end - begin) / max(reach, 1.0)) * (0.35 + 0.65 * invNoonFactor);
}

// ------------------------------------------------------------------ liquids (Unbound's look)

/** The noise smoothly between its texels (a linear filter's slope jumps at each one, which shows as lines). */
vec2 smoothNoise(vec2 uv) {
    ivec2 size = textureSize(Sampler3, 0);
    vec2 p = uv * vec2(size) - 0.5;
    vec2 i = floor(p), f = p - i;
    f = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
    ivec2 a = ivec2(mod(i, vec2(size))), b = ivec2(mod(i + 1.0, vec2(size)));
    vec2 n00 = texelFetch(Sampler3, a, 0).rg, n10 = texelFetch(Sampler3, ivec2(b.x, a.y), 0).rg;
    vec2 n01 = texelFetch(Sampler3, ivec2(a.x, b.y), 0).rg, n11 = texelFetch(Sampler3, b, 0).rg;
    return mix(mix(n00, n10, f.x), mix(n01, n11, f.x), f.y);
}

/** Two drifting layers of noise, crossing: the water's swell. */
float waveHeight(vec2 p) {
    float t = Time;
    return smoothNoise(p * 0.045 + vec2(t * 0.0045, t * 0.0030)).r * 0.65
         + smoothNoise(p * 0.11 + vec2(-t * 0.0060, t * 0.0075)).g * 0.35;
}

/** The surface's normal, tilted by the same slow waves whether the water lies still or falls (Unbound draws both alike). */
vec3 waterNormal(vec3 pos, vec3 n) {
    // the surface's own two directions: across and along a level one, across and down a falling one
    vec3 a = abs(n.y) > 0.7 ? vec3(1.0, 0.0, 0.0) : normalize(cross(vec3(0.0, 1.0, 0.0), n));
    vec3 b = cross(n, a);
    vec2 p = vec2(dot(pos, a), dot(pos, b));
    const float e = 0.15;
    float h = waveHeight(p);
    vec2 slope = vec2(waveHeight(p + vec2(e, 0.0)) - h, waveHeight(p + vec2(0.0, e)) - h) / e;
    return normalize(n - a * slope.x * 0.2 - b * slope.y * 0.2);
}

/**
 * Unbound's water. The scene keeps what lies behind it (the water only wrote its depth), so here it is seen through
 * the water bent by the ripples, its reds swallowed and fading into the water's own blue-teal, with the sky mirrored
 * at a glance and the sun glinting on the ripples. {@code amount} is how much water there is (a fall thins out below);
 * {@code behind} is the sky, where nothing stands behind it.
 */
vec3 shadeWater(vec3 pos, vec3 n, vec3 V, float shadow, float dither, vec3 lighting, vec3 behind, float depth, float amount) {
    vec3 nw = waterNormal(pos, n);
    // what's behind, refracted: the ripples' tilt shifts where it's read, unless that lands on something in front
    vec3 d = nw - n;
    vec2 q = uv + vec2(d.x + d.z, d.y + d.z * 0.5) * 0.035;
    if (texture(Sampler1, q).r < depth - 1e-5 || texture(Sampler7, q).r <= 0.004) q = uv;
    vec4 back = texture(Sampler0, q);
    vec3 seen = pow(back.rgb / max(back.a, 1e-3), vec3(2.2)) * lighting;
    seen = mix(behind, seen, back.a);
    vec3 light = toLinear(lightColor * shadow * shadowTime + ambientColor);
    vec3 body = vec3(0.02, 0.13, 0.2) * light;   // Unbound's blue-teal
    vec3 col = mix(seen * vec3(0.12, 0.42, 0.62), body, 0.55);
    // the ripples' light and shade, as the sky lights their slopes
    col *= 1.0 + 1.2 * (d.x * 0.6 + d.z * 0.4 + d.y);
    vec3 R = reflect(V, nw);
    float NdotV = max0(dot(normalize(n + nw), -V));
    float fresnel = 0.08 + 0.8 * pow(1.0 - NdotV, 4.0);
    vec3 sky = toLinear(GetSky(max(R.y, 0.02), dot(R, SunDir), dither, false, false));
    col = mix(col, sky * vec3(0.65, 0.82, 0.95), fresnel);
    vec3 H = normalize(lightDir - V);
    col += lightColor * pow(max0(dot(nw, H)), 400.0) * 24.0 * shadow * shadowTime * fresnel;
    return mix(seen, col, amount);
}

/** A light-emitting surface: unlit, and its bright parts (a lantern's flame, glowstone's crystals) glowing. */
vec3 shadeLight(vec3 col, vec3 albedo) {
    float lum = dot(albedo, vec3(0.299, 0.587, 0.114));
    return max(col, albedo * (0.8 + 3.2 * smoothstep(0.35, 0.85, lum)));
}

/** Lava: its own light, in slow-stirring brighter veins. */
vec3 shadeLava(vec3 albedo, vec3 pos) {
    float t = Time;
    float stir = texture(Sampler3, pos.xz * 0.06 + vec2(t * 0.002, -t * 0.0015)).b
               * texture(Sampler3, pos.xz * 0.15 + vec2(-t * 0.003, t * 0.0025) + pos.y * 0.05).r;
    return albedo * (2.2 + 4.0 * stir * stir);
}

// ------------------------------------------------------------------ the pass

/** The clouds through this pixel (none where there are none), whatever stands in front: the lighting keeps them for the sky. */
vec4 clouds(float dither) {
    if (CloudHeight <= -1e8) return vec4(0.0);
    // The camera's own ray through this pixel (an orthographic one's are parallel, looking down; the sky's lens is
    // only for its colour). Cloud space is the world scaled up, so the clouds come out smaller, and an orthographic ray
    // starts just above the cloud layer, wherever it meets it: a sea of clouds to the edges.
    vec3 near = worldAt(uv, 0.0);
    vec3 ray = normalize(worldAt(uv, 1.0) - near);
    if (CloudSea > 0.0) return seaOfClouds(Ortho > 0.5 ? near : CameraPos, ray, dither);
    float top = CloudHeight + 16.0 / CloudScale;
    vec3 from = Ortho > 0.5 ? near + ray * ((top - near.y) / min(ray.y, -1e-4) - 1.0) : CameraPos;
    if (Ortho > 0.5 && ray.y >= -1e-4) return vec4(0.0);
    return GetVolumetricClouds(CloudHeight * CloudScale, ray, dot(ray, SunDir), ray.y, dither, from * CloudScale);
}

void main() {
    timeOfDay();
    colors();
    if (Mode > 0.5 && Mode < 1.5) {
        fragColor = clouds(ign(gl_FragCoord.xy + 5.0));
        return;
    }

    float depth = texture(Sampler1, uv).r;
    vec4 sky = SkyInvViewProj * vec4(uv * 2.0 - 1.0, 1.0, 1.0);
    vec3 skyV = normalize(sky.xyz / sky.w);
    vec3 V = skyV;                                 // the sky's ray; a surface's below
    if (depth < 1.0) V = normalize(worldAt(uv, depth) - CameraPos);
    float VdotU = V.y, VdotS = dot(V, SunDir), VdotL = dot(V, lightDir);
    float dither = ign(gl_FragCoord.xy + 5.0);
    if (Mode > 1.5) {
        // only the light shafts, at half size: up to the surface, or on into the sky
        float reach = depth < 1.0 ? length(worldAt(uv, depth) - CameraPos) : Fog.y * 4.0;
        fragColor = vec4(shafts(V, reach, VdotL), 1.0);
        return;
    }

    // how much of the pixel the surfaces cover: less where something translucent (a fall fading out) lies over the sky
    float cover = depth < 1.0 ? texture(Sampler0, uv).a : 0.0;
    vec3 col = vec3(0.0), behind = vec3(0.0);
    float soften = 0.0;   // how much the picture should blur here: a fall as it thins out
    float dist = Fog.y * 4.0;
    if (cover < 0.999) {
        float skyUp = skyV.y, skySun = dot(skyV, SunDir);
        col = GetSky(skyUp, skySun, dither, true, true) + GetStars(skyV, skyUp, skySun);
        if (RoundSun > 0.5) col = roundSunMoon(col, skyV, skySun);
        else col += sunDisk(skyV) + moonDisk(skyV);
        // worked out at half size, its steps dithered: nine taps average the dither's pattern away
        vec2 t = 1.0 / vec2(textureSize(Sampler8, 0));
        vec4 c = vec4(0.0);
        float apart = CloudSea > 0.0 ? 0.9 : 1.6;
        for (int j = -1; j <= 1; j++) for (int i = -1; i <= 1; i++) c += texture(Sampler8, uv + t * vec2(i, j) * apart) / 9.0;
        col = mix(col, c.rgb, c.a);
        behind = col = toLinear(col);
    }
    if (depth < 1.0) {
        vec3 pos = worldAt(uv, depth);
        dist = length(pos - CameraPos);
        vec3 n = normalAt(uv, depth, pos);
        vec3 albedo = pow(texture(Sampler0, uv).rgb / max(cover, 1e-3), vec3(2.2));

        float NdotL = max0(dot(n, lightDir));
        float shadow = NdotL > 0.0 ? sunShadow(pos, n, NdotL) : 0.0;
        float ao = occlusion(pos, n, dist);
        // Unbound's surface light (mainLighting.glsl): faces shaded by their direction, more sun on east and west and
        // at noon on north and south, a little of it bounced into the shade; sun and block light add up as squares
        float absE2 = pow2(abs(n.x)), absN = abs(n.z);
        float directionShade = (0.75 + 0.25 * n.y) * (1.0 - 0.1 * absE2) * (1.0 + 0.075 * absN);
        vec3 sunM = lightColor * (1.0 + absE2 * 0.75);
        vec3 ambientM = mix(ambientColor, sunM, 0.05 * absN);
        sunM *= 1.0 + pow(noonFactor, 20.0) * (pow2(absN) * 0.8 - absE2 * 0.2);
        vec3 sunAndSky = sunM * NdotL * shadow * shadowTime + ambientM;
        vec3 blocks = pow(blockLight(pos, n), vec3(1.0 / 2.2));   // given as linear light
        vec3 sceneLighting = directionShade * ao * sqrt(sunAndSky * sunAndSky + blocks * blocks);
        sceneLighting = toLinear(sceneLighting);
        col = albedo * sceneLighting;   // (gamma albedo times lighting) to the 2.2, as Unbound ends up with
        vec4 material = texture(Sampler7, uv);
        if (material.r > 0.004) {
            col = shadeWater(pos, n, V, shadow, dither, sceneLighting, behind, depth, clamp01(material.a));
            cover = 1.0;   // the water saw to what lies behind it
            if (n.y < 0.7) soften = 1.0 - clamp01(material.a);
        }
        else if (material.g > 0.004) col = shadeLava(albedo, pos);
        else if (material.b > 0.004) col = shadeLight(col, albedo);

        float haze = smoothstep(Fog.x, Fog.y, dist);
        col = mix(col, toLinear(GetSky(VdotU, VdotS, dither, false, true)), haze);
        col = mix(behind, col, cover);
    }

    col += texture(Sampler9, uv).rgb * ShaftStrength;   // the light shafts, worked out at half size
    fragColor = vec4(col, soften);
}
