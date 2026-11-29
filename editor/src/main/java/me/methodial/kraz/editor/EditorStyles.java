package me.methodial.kraz.editor;

import me.methodial.apothecary.sheet.Sheet;
import me.methodial.apothecary.style.Color;
import me.methodial.apothecary.style.Length;
import me.methodial.apothecary.style.PointerEvents;
import me.methodial.apothecary.style.Tr;
import me.methodial.apothecary.theme.Colors;
import me.methodial.apothecary.theme.OreUI;

import static me.methodial.apothecary.sheet.Selector.*;

/**
 * The editor's layout, over the Ore UI kit and in Menuet's manner: the scene fills the screen and the tools float
 * over it on the kit's dark glass ({@code ore-glass}). Buttons are the kit's ({@code dark}, the active one
 * {@code primary}, see {@link EditorUi#on}), rows, headings, tiles and chips the kit's glass pieces ({@code ore-row},
 * {@code ore-heading}, {@code ore-tile}, {@code ore-chip}); this sheet only places them.
 */
final class EditorStyles {
    private EditorStyles() {
    }

    static Sheet sheet() {
        Sheet s = new Sheet("kraz-editor");

        // Menuet's void behind the scene: deep indigo at the top falling to near black.
        s.rule(cls("kz-page"), x -> x.full().bg(me.methodial.apothecary.style.Paint.linear(180, Color.hex("#1d1b2e"), Color.hex("#0b0a12"))));
        // The 3D view underneath everything.
        s.rule(cls("kz-stage"), x -> x.abs().inset(0));
        // The window, as Blender and Axiom arrange theirs: a menu bar, then docks around the view (each resizable by
        // the splitters between them), the status bar at the bottom, and floating windows over everything.
        // Containers let clicks fall through to the view; only cards, splitters and handles take them.
        s.rule(cls("kz-layer"), x -> x.abs().inset(0).col().itemsStretch().gap(0).pad(3).pointerEvents(PointerEvents.NONE));
        s.rule(cls("kz-card"), x -> x.col().pad(4, 5).gap(3).apply(OreUI.GLASS_PANEL).minW(0).minH(0).pointerEvents(PointerEvents.AUTO));

        s.rule(cls("kz-top"), x -> x.row().itemsCenter().gap(3).pad(2, 4).wrap().noShrink().mb(3));
        s.on(cls("kz-menu-btn"), r -> r.style(x -> x.pad(3, 6).pointer().noShrink().transition(Tr.colors(0.08f)))
                .hover(x -> x.bg(OreUI.ROW_HOVER)));
        s.rule(cls("kz-menu-btn").state("open"), x -> x.bg(OreUI.ROW_SELECTED).fg(OreUI.GOLD));

        s.rule(cls("kz-middle"), x -> x.row().itemsStretch().gap(0).grow().basis(0).minH(0).pointerEvents(PointerEvents.NONE));
        s.rule(cls("kz-dock"), x -> x.col().itemsStretch().gap(3).noShrink().minH(0).minW(0).pointerEvents(PointerEvents.NONE));
        s.rule(cls("kz-dock").withCls("bottom"), x -> x.row().itemsStretch());
        s.rule(cls("kz-center"), x -> x.row().itemsStart().gap(3).grow().basis(0).minW(0).minH(0).pad(0, 3).clip().pointerEvents(PointerEvents.NONE));

        // Splitters: a few pixels between docks, lit while hovered or dragged.
        s.on(cls("kz-split"), r -> r.style(x -> x.noShrink().pointerEvents(PointerEvents.AUTO).transition(Tr.colors(0.1f)))
                .hover(x -> x.bg(Colors.alpha(OreUI.GOLD, 0.25f))));
        s.rule(cls("kz-split").withCls("v"), x -> x.w(4).cursor(me.methodial.apothecary.style.Cursor.EW_RESIZE));
        s.rule(cls("kz-split").withCls("h"), x -> x.h(4).cursor(me.methodial.apothecary.style.Cursor.NS_RESIZE));

        // Windows: a title bar (drag it to move or undock) over the panel's content.
        s.rule(cls("kz-win"), x -> x.pad(0).gap(0).minH(0).minW(0));
        s.rule(cls("kz-win").in(cls("kz-dock")), x -> x.grow().basis(0));
        s.rule(cls("kz-win-head"), x -> x.row().itemsCenter().gap(4).pad(2, 3, 2, 5).noShrink().bg(Color.ofArgb(0x1AFFFFFF))
                .cursor(me.methodial.apothecary.style.Cursor.MOVE));
        s.rule(cls("kz-win-title"), x -> x.grow().minW(0).ellipsis().fg(OreUI.GOLD));
        s.rule(cls("kz-win-body"), x -> x.col().grow().basis(0).minH(0).minW(0).pad(4, 5).gap(3));
        s.rule(cls("kz-panel-col"), x -> x.col().grow().minH(0).gap(3));
        s.rule(cls("kz-float"), x -> x.abs().shadow(0, 4, 12, t -> Color.ofArgb(0x80000000)));
        s.rule(cls("kz-floats"), x -> x.abs().inset(0).pointerEvents(PointerEvents.NONE));
        s.rule(cls("kz-grip"), x -> x.abs().right(0).bottom(0).size(9).pointerEvents(PointerEvents.AUTO)
                .cursor(me.methodial.apothecary.style.Cursor.MOVE));
        // Where a dragged window would dock.
        s.rule(cls("kz-dock-hint"), x -> x.abs().bg(Colors.alpha(OreUI.GOLD, 0.2f)).border(1, OreUI.GOLD).pointerEvents(PointerEvents.NONE));

        // Blender's toolbar down the left of the view, and the navigation column on its right.
        // Both wrap into further columns when the view is too short for them, instead of running past it.
        s.rule(cls("kz-tools"), x -> x.col().wrap().itemsCenter().gap(0).pad(2).noShrink().minH(0).set(me.methodial.apothecary.style.Props.MAX_HEIGHT, Length.percent(100)));
        s.rule(cls("kz-nav-col"), x -> x.col().itemsEnd().gap(2).noShrink().minH(0).set(me.methodial.apothecary.style.Props.MAX_HEIGHT, Length.percent(100)).pointerEvents(PointerEvents.NONE).pushRight());
        s.rule(cls("kz-nav"), x -> x.size(70).pointerEvents(PointerEvents.AUTO).pointer());
        s.rule(cls("kz-nav-buttons"), x -> x.col().wrap().gap(0).pad(2).minH(0).shrink(1).pointerEvents(PointerEvents.AUTO));

        // The status bar: mouse hints, the latest message, scene numbers.
        s.rule(cls("kz-status-bar"), x -> x.row().itemsCenter().gap(8).pad(2, 6).noShrink().mt(3).apply(OreUI.GLASS_PANEL).pointerEvents(PointerEvents.AUTO));
        s.rule(cls("kz-hints"), x -> x.minW(0).ellipsis().opacity(0.75f).shrink(1));
        s.rule(cls("kz-stats"), x -> x.nowrap().noShrink().opacity(0.6f));

        s.rule(cls("kz-group"), x -> x.row().itemsCenter().gap(1));
        // Separators: the kit's hairlines, a button tall (or wide) between groups of buttons.
        s.rule(cls("kz-sep"), x -> x.h(18).mx(2));
        s.rule(cls("kz-hsep"), x -> x.w(18).my(2));
        s.rule(cls("kz-title"), x -> x.fg(OreUI.GOLD).pad(0, 2).noShrink());
        s.rule(cls("kz-status"), x -> x.opacity(0.75f).minW(0).ellipsis().grow().basis(0));
        s.rule(cls("kz-status").withCls("error"), x -> x.fg(me.methodial.apothecary.theme.Tokens.DANGER).opacity(1f));
        s.rule(cls("kz-muted"), x -> x.opacity(0.6f));
        s.rule(cls("kz-nowrap"), x -> x.nowrap().noShrink());
        // A hint that gives way first: it takes the leftover width and ends in "…" rather than wrapping.
        s.rule(cls("kz-hint"), x -> x.grow().basis(0).minW(0).ellipsis().textRight());

        // The current block/item swatch and its id beside it.
        s.rule(cls("kz-swatch"), x -> x.size(OreUI.FIELD_HEIGHT).noShrink().bg(OreUI.SUNKEN).pad(2));
        s.rule(cls("kz-field"), x -> x.minW(0));

        // Lists (outliner, inspector, library results): the kit's dense rows.
        s.rule(cls("kz-list"), x -> x.col().grow().minH(0).scrollY().pad(0, 4, 0, 0));
        s.rule(cls("ore-row").withCls("child"), x -> x.pl(14));
        s.rule(cls("kz-row-label"), x -> x.grow().minW(0).ellipsis());
        s.rule(cls("kz-row-eye"), x -> x.opacity(0.7f).noShrink().pointer());

        // Inspector rows: label left, field right; vectors put their three fields under the label.
        s.rule(cls("kz-prop"), x -> x.row().itemsCenter().gap(4).pad(2, 0).noShrink());
        s.rule(cls("kz-prop").withCls("vector"), x -> x.col().itemsStretch().gap(2));
        s.rule(cls("kz-prop-head"), x -> x.row().itemsCenter().gap(4));
        s.rule(cls("kz-prop-label"), x -> x.grow().minW(0).ellipsis().opacity(0.85f));
        s.rule(cls("kz-prop-fields"), x -> x.row().gap(2));
        s.rule(cls("kz-num"), x -> x.w(56).noShrink());
        s.rule(cls("kz-num").in(cls("kz-prop-fields")), x -> x.grow().basis(0).minW(0).w(Length.AUTO));
        s.rule(cls("kz-axis"), x -> x.fontSize(7).w(6).noShrink());
        s.rule(cls("kz-axis").withCls("x"), x -> x.fg(Color.hex("#ff6b6b")));
        s.rule(cls("kz-axis").withCls("y"), x -> x.fg(Color.hex("#7be07b")));
        s.rule(cls("kz-axis").withCls("z"), x -> x.fg(Color.hex("#6ba6ff")));
        s.rule(cls("kz-wide"), x -> x.w(Length.percent(100)));

        // Keyframe diamonds beside animatable values.
        s.rule(cls("kz-key"), x -> x.size(12).noShrink().pointer());

        // Library tiles: the kit's pickable tiles, square, in six columns.
        s.rule(cls("kz-grid"), x -> x.grid().cols(6).gap(2).noShrink());
        s.rule(cls("kz-tile"), x -> x.aspect(1).pad(2));

        // Help: shortcut chips.
        s.rule(cls("kz-shortcut"), x -> x.row().gap(6).itemsCenter().pad(1, 0));
        s.rule(cls("kz-chip"), x -> x.noShrink().minW(28).justifyCenter().textCenter());
        return s;
    }
}
