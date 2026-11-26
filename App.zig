//! A qt5ct and qt6ct color scheme of its own, generated whole for each, which the app also
//! selects in each program's config with the icon theme and fonts. Qt apps using the qt5ct or
//! qt6ct platform theme then take the theme's colors, and running ones take new colors after
//! each apply.

const App = @This();

const std = @import("std");
const kosm = @import("kosm");

/// Where qt5ct's scheme and config are. null: qt5ct is left alone.
qt5ct: ?Program = .{ .scheme = "~/.config/qt5ct/colors/{name}.conf", .config = "~/.config/qt5ct/qt5ct.conf" },
/// Where qt6ct's scheme and config are. null: qt6ct is left alone.
qt6ct: ?Program = .{ .scheme = "~/.config/qt6ct/colors/{name}.conf", .config = "~/.config/qt6ct/qt6ct.conf" },
/// How `{name}` in each scheme is filled: `kosm`, or the kosmos' name. Default: the theme's
/// `files`.
files: kosm.Theme.Files = .shared,
/// The icon theme Qt apps draw with (`Papirus-Dark`, `kosm`), `[Appearance]`'s `icon_theme` in
/// each program's config; the key must be there already. null (default): not written.
icon_theme: ?[]const u8 = null,
/// The fonts Qt apps draw with, `[Fonts]` in each program's config.
fonts: Fonts = .{},
/// Colors of the focused window.
active: Palette = .{},
/// Colors of unfocused windows. null: the same as `active`.
inactive: ?Palette = null,
/// Colors of disabled widgets. null: the same as `active`.
disabled: ?Palette = null,

/// One color group of the palette.
pub const Palette = @import("Palette.zig");

/// qt5ct's and qt6ct's `[Fonts]`; each key must be in the config already, as the program writes
/// both once its settings are saved.
pub const Fonts = struct {
    /// The font of all text: `general`. null (default): not written.
    general: ?Font = null,
    /// The fixed-width font of code and terminals: `fixed`. null (default): not written.
    fixed: ?Font = null,
};

/// A font as qt5ct and qt6ct save it, at its regular weight.
pub const Font = struct {
    /// The family (`Maple Mono Normal NFP`); it cannot hold a comma.
    family: []const u8,
    /// The size in points, above 0; fractions are kept.
    size: f64,
};

/// One of qt5ct and qt6ct.
pub const Program = struct {
    /// The scheme file kosm owns, listed in the program by its file name; `{name}` is filled as
    /// the app's `files` says.
    scheme: []const u8,
    /// The program's config, where the app sets `[Appearance]`'s `color_scheme_path` to the
    /// scheme and `custom_palette` to true; both keys must be there already, as the program
    /// writes them once a scheme is picked in it. After each apply its modification time is
    /// updated, which makes running Qt apps re-read their colors and fonts. null: the config is
    /// not touched, and running apps keep their colors until restarted.
    config: ?[]const u8,
    /// The widget style Qt apps draw with, `[Appearance]`'s `style` (`Darkly`, `Breeze`,
    /// `Fusion`); the key must be in the config already. null: not written.
    style: ?[]const u8 = null,
    /// Whether the scheme keeps its colors' alpha, so windows show the theme's background
    /// alpha. Only a style drawing translucent windows, such as Darkly, shows it; Breeze and
    /// Fusion draw a translucent window darker instead. Darkly paints a window's background
    /// twice, so each alpha is written lowered to show as the color's own after two layers. A
    /// window turns translucent only when its app starts. Default false: every color is written
    /// opaque.
    translucent: bool = false,
};

/// Colors from the theme: windows and inputs from the background role with the theme's
/// background alpha, bevels from its lightness steps, text from the foreground role, selections from the theme's `state.selected`,
/// links from the link role and the accent from the accent role. Disabled text takes the theme's `state.disabled`.
pub fn from(theme: kosm.Theme) App {
    const variations = theme.variations;
    const foreground = theme.roles.foreground;
    const background = theme.asBackground(theme.roles.background);
    const button = variations.surface.raised.apply(background);
    const active: Palette = .{
        .window_text = foreground,
        .button = button,
        .light = variations.lightness.lighter.apply(button),
        .midlight = variations.lightness.light.apply(button),
        .dark = variations.lightness.darker.apply(button),
        .mid = variations.lightness.dark.apply(button),
        .text = foreground,
        .bright_text = variations.emphasis.strong.apply(foreground),
        .button_text = foreground,
        .base = background,
        .window = background,
        .shadow = variations.surface.shadow.apply(background),
        .highlight = variations.state.selected.apply(background),
        .highlighted_text = variations.emphasis.strong.apply(foreground),
        .link = theme.roles.link,
        .link_visited = variations.state.visited.apply(theme.roles.link),
        .alternate_base = variations.surface.sunken.apply(background),
        .no_role = background,
        .tool_tip_base = variations.surface.overlay.apply(background),
        .tool_tip_text = foreground,
        .placeholder_text = variations.state.placeholder.apply(foreground),
        .accent = theme.roles.accent,
    };
    var disabled = active;
    inline for (.{ "window_text", "text", "bright_text", "button_text", "highlighted_text", "tool_tip_text" }) |role| {
        @field(disabled, role) = variations.state.disabled.apply(@field(active, role).?);
    }
    return .{ .files = theme.files, .active = active, .disabled = disabled };
}

/// The roles Qt 5 knows: every `Palette` field but `accent`.
const qt5_roles = @typeInfo(Palette).@"struct".field_names.len - 1;

/// What `kosm doctor` checks: qt6ct installed when it is set, else qt5ct.
pub fn checkup(self: App) kosm.Checkup {
    if (self.qt6ct != null) return .{ .program = .{ .command = "qt6ct" } };
    if (self.qt5ct != null) return .{ .program = .{ .command = "qt5ct" } };
    return .{};
}

/// Writes each program's scheme whole, then selects it in the program's config.
pub fn apply(self: App, output: *kosm.Output) !void {
    if (self.qt5ct) |program| try self.write(output, program, false);
    if (self.qt6ct) |program| try self.write(output, program, true);
}

/// Updates each program's config's modification time without creating a missing one: qt5ct
/// and qt6ct watch their config's folder, not the scheme, and re-read colors and fonts in every
/// running app about a second later.
pub fn reload(self: App, reloader: *kosm.Reloader) !void {
    inline for (.{ self.qt5ct, self.qt6ct }) |maybe_program| {
        if (maybe_program) |program| {
            if (program.config) |config| try reloader.run(&.{ "touch", "-c", config });
        }
    }
}

fn write(self: App, output: *kosm.Output, program: Program, with_accent: bool) !void {
    const scheme = try output.namedFile(program.scheme, self.files);
    const groups = [_]struct { []const u8, Palette }{
        .{ "active_colors", self.active },
        .{ "inactive_colors", self.inactive orelse self.active },
        .{ "disabled_colors", self.disabled orelse self.active },
    };
    var entries: [groups.len]kosm.Value.Entry = undefined;
    for (groups, &entries) |group, *entry| {
        entry.* = .{ .key = group[0], .value = try colorList(output, scheme, group[0], group[1], with_accent, program.translucent) };
    }
    try output.generate(.{ .file = scheme, .lang = "qt" }, kosm.Value{ .table = &.{
        .{ .key = "ColorScheme", .value = .{ .table = &entries } },
    } });
    const config = program.config orelse return;
    var settings = try output.edit(.{ .files = config, .lang = "qt" });
    try settings.set("Appearance.color_scheme_path", try absolute(output, scheme));
    try settings.set("Appearance.custom_palette", true);
    if (program.style) |style| try settings.set("Appearance.style", style);
    if (self.icon_theme) |name| try settings.set("Appearance.icon_theme", name);
    inline for (.{ "general", "fixed" }) |key| {
        if (@field(self.fonts, key)) |font|
            try settings.set("Fonts." ++ key, try fontText(output, config, key, font, with_accent));
    }
}

/// `#aarrggbb, #aarrggbb, ...` in Qt's role order, failing on a role left null; every alpha
/// is 1 unless `translucent`, and lowered for two layers if it is.
fn colorList(output: *kosm.Output, file: []const u8, group: []const u8, palette: Palette, with_accent: bool, translucent: bool) !kosm.Value {
    var parts: std.ArrayList(kosm.Value) = .empty;
    inline for (@typeInfo(Palette).@"struct".field_names, 0..) |role, index| {
        const written = index < qt5_roles or with_accent;
        if (written) {
            if (@field(palette, role)) |color| {
                var written_color = color;
                written_color.alpha = if (translucent) underTwoLayers(color.alpha) else 1;
                if (index != 0) try parts.append(output.allocator, .{ .raw = ", " });
                try parts.append(output.allocator, .{ .color = written_color });
            } else if (index < qt5_roles) {
                return output.fail(file, "{s}: role '{s}' is null, but Qt needs every role in order", .{ group, role });
            }
        }
    }
    return .{ .joined = parts.items };
}

/// `font` as Qt saves it: Qt 6's 16 fields and empty style name, features and axes after the
/// family and size, or Qt 5's 10. Qt reads either from the family and size on, so a comma in
/// the family or a size of 0 is an error.
fn fontText(output: *kosm.Output, file: []const u8, key: []const u8, font: Font, qt6: bool) ![]const u8 {
    if (std.mem.indexOfScalar(u8, font.family, ',') != null)
        return output.fail(file, "fonts.{s}: the family \"{s}\" holds a comma, which Qt reads as the end of the family", .{ key, font.family });
    if (!(font.size > 0) or !std.math.isFinite(font.size))
        return output.fail(file, "fonts.{s}: the size {d} is not above 0", .{ key, font.size });
    const rest = if (qt6) "-1,5,400,0,0,0,0,0,0,0,0,0,0,1,,0,0" else "-1,5,50,0,0,0,0,0";
    return std.fmt.allocPrint(output.allocator, "{s},{d},{s}", .{ font.family, font.size, rest });
}

/// The alpha that, painted twice, shows as `alpha`: 1 - (1 - a)^2 = alpha.
fn underTwoLayers(alpha: f64) f64 {
    return 1 - @sqrt(1 - std.math.clamp(alpha, 0, 1));
}

/// Qt reads `color_scheme_path` as it is, so `~/` is spelled out.
fn absolute(output: *kosm.Output, path: []const u8) ![]const u8 {
    if (!std.mem.startsWith(u8, path, "~/")) return path;
    return std.fmt.allocPrint(output.allocator, "{s}{s}", .{ output.home, path[1..] });
}

const testing = std.testing;
const adapter = @import("root.zig").adapter;

const Fixture = struct {
    tmp: testing.TmpDir,
    arena: std.heap.ArenaAllocator,
    plan: kosm.Plan,
    diagnostics: kosm.Diagnostics = .{},
    warnings: kosm.Warnings = undefined,
    home_buffer: [std.Io.Dir.max_path_bytes]u8 = undefined,
    output: kosm.Output = undefined,

    fn init(fixture: *Fixture, config: ?[]const u8) !void {
        fixture.* = .{ .tmp = testing.tmpDir(.{}), .arena = .init(testing.allocator), .plan = .init(testing.allocator, testing.io) };
        if (config) |text| {
            try fixture.tmp.dir.createDirPath(testing.io, ".config/qt6ct");
            try fixture.tmp.dir.writeFile(testing.io, .{ .sub_path = ".config/qt6ct/qt6ct.conf", .data = text });
        }
        fixture.warnings = .init(fixture.arena.allocator());
        const length = try fixture.tmp.dir.realPath(testing.io, &fixture.home_buffer);
        fixture.output = .{
            .allocator = fixture.arena.allocator(),
            .home = fixture.home_buffer[0..length],
            .adapters = &.{adapter},
            .plan = &fixture.plan,
            .diagnostics = &fixture.diagnostics,
            .warnings = &fixture.warnings,
            .app = "qtct",
            .kosmos = "krystallos.dark",
        };
    }

    fn deinit(fixture: *Fixture) void {
        fixture.plan.deinit();
        fixture.arena.deinit();
        fixture.tmp.cleanup();
    }

    fn planned(fixture: *Fixture, display_path: []const u8) []const u8 {
        for (fixture.plan.files.items) |file| {
            if (std.mem.eql(u8, file.display_path, display_path)) return file.new;
        }
        return "(not planned)";
    }
};

/// The start of a config qt6ct wrote, with its byte arrays and quoted fonts.
const qt6ct_conf =
    \\[Appearance]
    \\color_scheme_path=/home/nn/.config/qt6ct/colors/Ricer.conf
    \\custom_palette=false
    \\icon_theme=Ricer
    \\
    \\[Fonts]
    \\fixed="Maple Mono Normal NFP,13,-1,5,400,0,0,0,0,0,0,0,0,0,0,1,Regular,0,0"
    \\
    \\[Interface]
    \\gui_effects=@Invalid()
    \\
    \\[PaletteEditor]
    \\geometry=@ByteArray(\x1\xd9\xd0\xcb\0\x3\0\0\0\0\0\0)
    \\
;

/// The colors of one group's line in a generated scheme.
fn roles(allocator: std.mem.Allocator, scheme: []const u8, group: []const u8) ![]const []const u8 {
    var lines = std.mem.splitScalar(u8, scheme, '\n');
    while (lines.next()) |line| {
        if (!std.mem.startsWith(u8, line, group) or line[group.len] != '=') continue;
        var colors: std.ArrayList([]const u8) = .empty;
        var parts = std.mem.splitSequence(u8, line[group.len + 1 ..], ", ");
        while (parts.next()) |part| try colors.append(allocator, part);
        return colors.items;
    }
    return error.TestUnexpectedResult;
}

const test_theme = kosm.Theme.from(.{ .palette = .{ .black = kosm.hex("041c26"), .white = kosm.hex("a3c5cc"), .cyan = kosm.hex("2d8699") }, .mode = .dark });

test "each program gets every role in Qt's order, qt6ct the accent too, and its config selects the scheme" {
    var fixture: Fixture = undefined;
    try fixture.init(qt6ct_conf);
    defer fixture.deinit();
    var app = from(test_theme);
    app.qt5ct.?.config = null;
    try app.apply(&fixture.output);

    const qt5 = try roles(fixture.arena.allocator(), fixture.planned("~/.config/qt5ct/colors/kosm.conf"), "active_colors");
    try testing.expectEqual(qt5_roles, qt5.len);
    try testing.expectEqualStrings("#ffa3c5cc", qt5[0]);
    try testing.expectEqualStrings("#ff041c26", qt5[9]);
    try testing.expectEqualStrings("#ff041c26", qt5[10]);
    try testing.expectEqualStrings("#ff2d8699", qt5[14]);
    const qt6 = try roles(fixture.arena.allocator(), fixture.planned("~/.config/qt6ct/colors/kosm.conf"), "disabled_colors");
    try testing.expectEqual(qt5_roles + 1, qt6.len);
    try testing.expectEqualStrings("#ff2d8699", qt6[qt5_roles]);
    try testing.expect(!std.mem.eql(u8, qt6[0], qt5[0]));

    const config = fixture.planned("~/.config/qt6ct/qt6ct.conf");
    const expected_path = try std.fmt.allocPrint(fixture.arena.allocator(), "color_scheme_path={s}/.config/qt6ct/colors/kosm.conf\ncustom_palette=true\n", .{fixture.output.home});
    try testing.expect(std.mem.indexOf(u8, config, expected_path) != null);
    try testing.expect(std.mem.endsWith(u8, config, "geometry=@ByteArray(\\x1\\xd9\\xd0\\xcb\\0\\x3\\0\\0\\0\\0\\0\\0)\n"));
}

test "a role left null fails naming the group and role, and nothing is written" {
    var fixture: Fixture = undefined;
    try fixture.init(null);
    defer fixture.deinit();
    var app = from(test_theme);
    app.qt6ct = null;
    app.qt5ct.?.config = null;
    var disabled = app.disabled.?;
    disabled.shadow = null;
    app.disabled = disabled;
    try testing.expectError(error.AppFailed, app.apply(&fixture.output));
    try testing.expectEqualStrings("disabled_colors: role 'shadow' is null, but Qt needs every role in order", fixture.diagnostics.message());
    try testing.expectEqualStrings("~/.config/qt5ct/colors/kosm.conf", fixture.diagnostics.file);
    try testing.expect(!fixture.plan.hasChanges());
}

test "per kosmos, each scheme is named after the kosmos and selected by that path" {
    var fixture: Fixture = undefined;
    try fixture.init(qt6ct_conf);
    defer fixture.deinit();
    var theme = test_theme;
    theme.files = .per_kosmos;
    var app = from(theme);
    app.qt5ct.?.config = null;
    try app.apply(&fixture.output);

    try testing.expect(std.mem.startsWith(u8, fixture.planned("~/.config/qt5ct/colors/krystallos.dark.conf"), "[ColorScheme]\n"));
    const expected_path = try std.fmt.allocPrint(fixture.arena.allocator(), "color_scheme_path={s}/.config/qt6ct/colors/krystallos.dark.conf\n", .{fixture.output.home});
    try testing.expect(std.mem.indexOf(u8, fixture.planned("~/.config/qt6ct/qt6ct.conf"), expected_path) != null);
}

test "the background's alpha is written only for a translucent program, alpha first, lowered for two layers" {
    var fixture: Fixture = undefined;
    try fixture.init(null);
    defer fixture.deinit();
    var theme = test_theme;
    theme.background_alpha = 0.5;
    var app = from(theme);
    app.qt5ct.?.config = null;
    app.qt6ct.?.config = null;
    app.qt6ct.?.translucent = true;
    try app.apply(&fixture.output);

    const qt5 = try roles(fixture.arena.allocator(), fixture.planned("~/.config/qt5ct/colors/kosm.conf"), "active_colors");
    try testing.expectEqualStrings("#ff041c26", qt5[10]);
    const qt6 = try roles(fixture.arena.allocator(), fixture.planned("~/.config/qt6ct/colors/kosm.conf"), "active_colors");
    try testing.expectEqualStrings("#4b041c26", qt6[10]);
    try testing.expectEqualStrings("#4b041c26", qt6[9]);
    try testing.expectEqualStrings("#ffa3c5cc", qt6[0]);
}

test "a set style is written to the program's config" {
    var fixture: Fixture = undefined;
    try fixture.init("[Appearance]\ncolor_scheme_path=/a.conf\ncustom_palette=false\nstyle=Breeze\n");
    defer fixture.deinit();
    var app = from(test_theme);
    app.qt5ct = null;
    app.qt6ct.?.style = "Darkly";
    try app.apply(&fixture.output);
    try testing.expect(std.mem.endsWith(u8, fixture.planned("~/.config/qt6ct/qt6ct.conf"), "custom_palette=true\nstyle=Darkly\n"));
}

test "a set icon theme is written to each program's config" {
    var fixture: Fixture = undefined;
    try fixture.init(qt6ct_conf);
    defer fixture.deinit();
    var app = from(test_theme);
    app.qt5ct = null;
    app.icon_theme = "kosm";
    try app.apply(&fixture.output);
    try testing.expect(std.mem.indexOf(u8, fixture.planned("~/.config/qt6ct/qt6ct.conf"), "custom_palette=true\nicon_theme=kosm\n") != null);
}

test "fonts are written in each program's Qt format, inside the quotes the program wrote" {
    var fixture: Fixture = undefined;
    try fixture.init(null);
    defer fixture.deinit();
    const fonts_conf = "[Appearance]\ncolor_scheme_path=/a.conf\ncustom_palette=false\n\n[Fonts]\nfixed=\"Sans,10,-1,5,50,0,0,0,0,0\"\ngeneral=\"Sans,10,-1,5,50,0,0,0,0,0\"\n";
    for ([_][]const u8{ ".config/qt5ct", ".config/qt6ct" }) |folder| try fixture.tmp.dir.createDirPath(testing.io, folder);
    try fixture.tmp.dir.writeFile(testing.io, .{ .sub_path = ".config/qt5ct/qt5ct.conf", .data = fonts_conf });
    try fixture.tmp.dir.writeFile(testing.io, .{ .sub_path = ".config/qt6ct/qt6ct.conf", .data = fonts_conf });
    var app = from(test_theme);
    app.fonts = .{ .general = .{ .family = "Maple Mono", .size = 12.5 }, .fixed = .{ .family = "Iosevka", .size = 13 } };
    try app.apply(&fixture.output);
    try testing.expect(std.mem.endsWith(u8, fixture.planned("~/.config/qt5ct/qt5ct.conf"), "fixed=\"Iosevka,13,-1,5,50,0,0,0,0,0\"\ngeneral=\"Maple Mono,12.5,-1,5,50,0,0,0,0,0\"\n"));
    try testing.expect(std.mem.endsWith(u8, fixture.planned("~/.config/qt6ct/qt6ct.conf"), "fixed=\"Iosevka,13,-1,5,400,0,0,0,0,0,0,0,0,0,0,1,,0,0\"\ngeneral=\"Maple Mono,12.5,-1,5,400,0,0,0,0,0,0,0,0,0,0,1,,0,0\"\n"));
}

test "a font family with a comma fails naming the key, and nothing is written" {
    var fixture: Fixture = undefined;
    try fixture.init("[Appearance]\ncolor_scheme_path=/a.conf\ncustom_palette=false\n\n[Fonts]\ngeneral=\"Sans,10\"\n");
    defer fixture.deinit();
    var app = from(test_theme);
    app.qt5ct = null;
    app.fonts.general = .{ .family = "Maple, Mono", .size = 12 };
    try testing.expectError(error.AppFailed, app.apply(&fixture.output));
    try testing.expect(std.mem.startsWith(u8, fixture.diagnostics.message(), "fonts.general: the family"));
}

test "reload touches each existing config and never creates a missing one" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    try tmp.dir.createDirPath(testing.io, ".config/qt6ct");
    try tmp.dir.writeFile(testing.io, .{ .sub_path = ".config/qt6ct/qt6ct.conf", .data = qt6ct_conf });
    var home_buffer: [std.Io.Dir.max_path_bytes]u8 = undefined;
    const home = home_buffer[0..try tmp.dir.realPath(testing.io, &home_buffer)];
    var reloader: kosm.Reloader = .{ .io = testing.io, .home = home };
    const app: App = .{};
    try app.reload(&reloader);
    try testing.expectError(error.FileNotFound, tmp.dir.access(testing.io, ".config/qt5ct/qt5ct.conf", .{}));
    try tmp.dir.access(testing.io, ".config/qt6ct/qt6ct.conf", .{});
}

test "an alpha lowered for two layers shows as itself once painted twice" {
    for ([_]f64{ 0, 0.1, 0.5, 0.9, 1 }) |alpha| {
        const lowered = underTwoLayers(alpha);
        try testing.expectApproxEqAbs(alpha, 1 - (1 - lowered) * (1 - lowered), 1e-12);
    }
}

test "checkup asks for qt6ct, else qt5ct, else nothing" {
    try testing.expectEqualStrings("qt6ct", (App{}).checkup().program.?.command.?);
    try testing.expectEqualStrings("qt5ct", (App{ .qt6ct = null }).checkup().program.?.command.?);
    try testing.expectEqual(null, (App{ .qt5ct = null, .qt6ct = null }).checkup().program);
}
