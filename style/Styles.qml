// SPDX-License-Identifier: GPL-3.0-only
//
// The frame's three styles: light glass, dark glass or a solid colour for the
// frame and everything else the Omarchy shell draws (panels, menus,
// notifications, tooltips, password prompts, the lock screen), with the
// colours worked out from whatever theme is active. A fourth, Custom, takes
// a colour of the user's own in place of the theme's, solid or as glass of
// an opacity they choose, with the looks they keep as favourites.
//
// It changes no theme and writes no theme file. The shell already merges a
// user layer over the active theme's shell.toml (Commons.Color.userShellValues,
// what ~/.config/omarchy/shell.toml feeds); this adds its tokens to that layer
// in memory and takes them out again when the frame is unloaded. Glass also
// needs Hyprland to blur behind the surfaces, which Hypr.js asks for at run
// time. Switch to another bar, or disable or remove the plugin, and the
// theme's own look is back.
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.UPower
import qs.Commons
import qs.Commons as Commons
import "Custom.js" as Custom
import "Hypr.js" as Hypr
import "MenuEntry.js" as MenuEntry
import "Palette.js" as Palette
import "Settings.js" as Settings

Item {
  id: root

  // What the shell hands the frame (Frame.qml passes both on): its API for
  // plugins, and the `liminal` object of shell.json's `bar` subtree.
  property var shell: null
  property var source: ({})

  readonly property string home: Quickshell.env("HOME")
  readonly property string shellConfigPath: home + "/.config/omarchy/shell.json"
  readonly property string menuPath: home + "/.config/omarchy/extensions/omarchy-menu.jsonc"

  // The style asked for: `style` in the settings.
  property string style: Palette.DEFAULT_STYLE

  // Glass costs power whenever the screen repaints (the README has the
  // numbers), so it can step aside for solid while the machine is on battery:
  // `solidOnBattery` in the settings.
  property bool solidOnBattery: false
  readonly property bool onBattery: UPower.onBattery
  readonly property bool savingPower: root.solidOnBattery && root.onBattery
  // The style on screen: the one asked for, or solid while that holds. Custom
  // stays custom, with its own colour drawn solid.
  readonly property string shown: root.savingPower && root.style !== Palette.CUSTOM ? "solid" : root.style
  onShownChanged: root.apply()
  onSavingPowerChanged: root.apply()

  // Update Automatically: `autoUpdate` in the settings. While it is on,
  // bundle/Bundle.qml keeps a script among Omarchy's post-update hooks that
  // updates Liminal after each system update. Off unless turned on.
  property bool autoUpdate: false

  // Lock Screen: `lockScreen` in the settings. While it is on, and this
  // Omarchy is one Liminal's lock screen is known to work with,
  // bundle/sync.sh has it stand in for Omarchy's own. Off unless turned on.
  property bool lockScreen: false

  // The Custom style's look, { color, glass, opacity }, and the looks kept
  // as favourites: `custom` and `favorites` in the settings (Custom.js).
  property var custom: Custom.normalize(null)
  property var favorites: []
  onCustomChanged: if (root.style === Palette.CUSTOM) root.apply()

  // Set once the user's own layer has been read; nothing is applied before.
  property bool ready: false

  // False where Hyprland will not blur behind the glass (software rendering).
  property bool blurAvailable: true
  // What Palette.compute last returned: colours, opacities, contrast.
  property var current: null

  // The shell's user layer as it is without Liminal's tokens, to merge over
  // and to put back.
  property var userValues: ({})
  property bool writing: false
  property bool applied: false
  readonly property string marker: "liminal.style"

  // This shell has the theme layer Liminal builds on. One that renamed it gets
  // the frame in the theme's own colours, and a line in the log, rather than
  // a broken restyle.
  readonly property bool supported: typeof Commons.Color.mergeShell === "function"
    && Commons.Color.userShellValues !== undefined && Commons.Color.themeShellValues !== undefined

  Translations {
    id: strings
    directory: Qt.resolvedUrl("../i18n")
  }

  function colorHex(color) {
    return Palette.hex([color.r, color.g, color.b])
  }

  // The active theme: its palette, and the bar colour its shell.toml names
  // when that is a plain colour.
  function theme() {
    var bar = Commons.Color.themeShellValues["bar.background"]
    return {
      background: colorHex(Commons.Color.background),
      foreground: colorHex(Commons.Color.foreground),
      accent: colorHex(Commons.Color.accent),
      urgent: colorHex(Commons.Color.urgent),
      bar: Palette.isHex(bar) ? bar : ""
    }
  }

  function withoutLiminal(values) {
    var out = ({})
    var mine = root.current ? root.current.values : ({})
    for (var key in values) if (key !== root.marker && mine[key] === undefined) out[key] = values[key]
    return out
  }

  function apply() {
    if (!root.supported || !root.ready) return
    var result = Palette.compute(root.shown, root.theme(), { blur: root.blurAvailable, custom: root.custom, solid: root.savingPower })
    var merged = ({})
    for (var key in root.userValues) merged[key] = root.userValues[key]
    for (var token in result.values) merged[token] = result.values[token]
    merged[root.marker] = result.style

    root.current = result
    root.writing = true
    Commons.Color.userShellValues = merged
    Commons.Color.mergeShell()
    root.writing = false
    root.applied = true
    root.syncGlass()
  }

  function scheduleApply() {
    Qt.callLater(root.apply)
  }

  function restore() {
    if (!root.applied || !root.supported) return
    root.writing = true
    Commons.Color.userShellValues = root.userValues
    Commons.Color.mergeShell()
    root.writing = false
    root.applied = false
  }

  Connections {
    target: Commons.Color

    function onBackgroundChanged() { root.scheduleApply() }
    function onForegroundChanged() { root.scheduleApply() }
    function onAccentChanged() { root.scheduleApply() }
    function onUrgentChanged() { root.scheduleApply() }
    function onThemeShellValuesChanged() { root.scheduleApply() }
    // The user's own ~/.config/omarchy/shell.toml was read again (text size,
    // say): that is the layer to build on now.
    function onUserShellValuesChanged() {
      if (root.writing || !root.supported) return
      if (Commons.Color.userShellValues[root.marker] !== undefined) return
      root.userValues = Commons.Color.userShellValues
      root.scheduleApply()
    }
  }

  // ---------------------------------------------------------------- settings

  function readSettings() {
    var settings = root.source && typeof root.source === "object" ? root.source : ({})
    root.solidOnBattery = settings.solidOnBattery === true
    root.autoUpdate = settings.autoUpdate === true
    root.lockScreen = Settings.lockSetting(settings) === "on"
    // Assigned only when they differ, so reading back what was just saved
    // does not restyle the shell a second time.
    var custom = Custom.normalize(settings.custom)
    if (JSON.stringify(custom) !== JSON.stringify(root.custom)) root.custom = custom
    var favorites = Custom.normalizeFavorites(settings.favorites)
    if (JSON.stringify(favorites) !== JSON.stringify(root.favorites)) root.favorites = favorites
    root.style = Palette.normalizeStyle(settings.style)
  }

  onSourceChanged: root.readSettings()

  // Kept beside the frame's own settings, in the `liminal` object of
  // shell.json's `bar` subtree, the one part of the config the shell lets a
  // bar write. Only what differs from the default is written, so a frame left
  // as it came adds nothing to the file.
  function save(key, value, fallback) {
    if (!root.shell || typeof root.shell.mutateShellConfig !== "function") return
    root.shell.mutateShellConfig(function(config) {
      Settings.store(config, key, value, fallback)
    })
  }

  function setStyle(next) {
    if (!Palette.isStyle(next)) return false
    root.style = next
    root.save("style", next, Palette.DEFAULT_STYLE)
    return true
  }

  function setSolidOnBattery(on) {
    root.solidOnBattery = on
    root.save("solidOnBattery", on, false)
  }

  function setAutoUpdate(on) {
    root.autoUpdate = on
    root.save("autoUpdate", on, false)
  }

  function setLockScreen(on) {
    if (!root.shell || typeof root.shell.mutateShellConfig !== "function") return
    root.shell.mutateShellConfig(function(config) {
      Settings.storeLock(config, on)
    })
  }

  // ---------------------------------------------------------------- custom

  // Makes `look` the Custom style's and switches to it: a change to the
  // custom colour is something to see at once.
  function setCustom(look) {
    var next = Custom.normalize(look)
    if (JSON.stringify(next) !== JSON.stringify(root.custom)) {
      root.custom = next
      root.save("custom", Custom.stored(next), null)
    }
    root.setStyle(Palette.CUSTOM)
  }

  function setCustomColor(text) {
    var color = Custom.parseColor(text)
    if (!color) return false
    root.setCustom({ color: color, glass: root.custom.glass, opacity: root.custom.opacity })
    return true
  }

  function setCustomGlass(on) {
    root.setCustom({ color: root.custom.color, glass: on, opacity: root.custom.opacity })
  }

  // Naming an opacity is asking for glass.
  function setCustomOpacity(text) {
    var opacity = Custom.parseOpacity(text)
    if (isNaN(opacity)) return false
    root.setCustom({ color: root.custom.color, glass: true, opacity: opacity })
    return true
  }

  function saveFavorites(next) {
    root.favorites = next
    root.save("favorites", next.length ? next : null, null)
  }

  // The favourite on screen, by its place in the list, or -1.
  function favoriteInUse() {
    return root.style === Palette.CUSTOM ? Custom.favoriteIndex(root.favorites, root.custom) : -1
  }

  // "saved", "kept" (it is one already), "none" (no colour to save) or "full".
  function saveFavorite() {
    if (!root.custom.color) return "none"
    if (Custom.favoriteIndex(root.favorites, root.custom) !== -1) return "kept"
    if (root.favorites.length >= Custom.MAX_FAVORITES) return "full"
    root.saveFavorites(Custom.addFavorite(root.favorites, root.custom))
    return "saved"
  }

  function useFavorite(index) {
    if (!(index >= 0 && index < root.favorites.length)) return false
    var favorite = Custom.normalize(root.favorites[index])
    // A favourite that is not glass leaves the opacity for the next glass alone.
    root.setCustom({ color: favorite.color, glass: favorite.glass, opacity: favorite.glass ? favorite.opacity : root.custom.opacity })
    return true
  }

  function removeFavorite(index) {
    if (!(index >= 0 && index < root.favorites.length)) return false
    root.saveFavorites(Custom.removeFavorite(root.favorites, index))
    return true
  }

  function percentLabel(opacity) {
    return strings.t("custom.percent").arg(Commons.I18n.formatNumber(Custom.percent(opacity)))
  }

  // A favourite as its row reads: the colour, and the glass with its opacity.
  function favoriteLabel(favorite) {
    var look = Custom.normalize(favorite)
    if (!look.glass) return look.color
    return strings.t("custom.favoriteGlass").arg(look.color).arg(Commons.I18n.formatNumber(Custom.percent(look.opacity)))
  }

  function favoriteLabels() {
    var labels = []
    for (var i = 0; i < root.favorites.length; i++) labels.push(root.favoriteLabel(root.favorites[i]))
    return labels
  }

  function tell(key) {
    Quickshell.execDetached(["omarchy-notification-send", strings.t("menu.title"), strings.t(key)])
  }

  // A colour from anywhere on screen: hyprpicker, started once the menu that
  // asked for it has had time to close, so it is not in the picture.
  function pickColor() {
    if (!pickProcess.running) pickDelay.restart()
  }

  Timer {
    id: pickDelay
    interval: 350
    onTriggered: pickProcess.running = true
  }

  Process {
    id: pickProcess

    command: ["hyprpicker", "--format=hex", "--no-fancy"]
    stdout: StdioCollector {
      id: pickAnswer
    }
    // The colour is the last thing it prints that reads as one, whatever
    // else a later hyprpicker says around it. Escape leaves nothing to read,
    // and the colour is then left as it was. (No --quiet: hyprpicker 0.4.8
    // takes that to mean the colour too.)
    onExited: function(exitCode) {
      if (exitCode !== 0) return
      var found = String(pickAnswer.text || "").match(/#[0-9a-fA-F]{6}\b/g)
      if (found) root.setCustomColor(found[found.length - 1])
    }
  }

  // One prompt at a time, in the Omarchy menu: a colour typed in, an opacity
  // from a list, or a favourite to remove.
  property string asking: ""

  function ask(kind, command) {
    if (askProcess.running) return
    root.asking = kind
    askProcess.command = command
    askProcess.running = true
  }

  function askColor() {
    root.ask("color", ["omarchy-menu-input", strings.t("custom.enterPrompt")])
  }

  function askOpacity() {
    var options = []
    var selected = []
    for (var i = 0; i < Custom.OPACITY_CHOICES.length; i++) {
      var label = root.percentLabel(Custom.OPACITY_CHOICES[i] / 100)
      options.push(label)
      if (Custom.OPACITY_CHOICES[i] === Custom.percent(root.custom.opacity)) selected = ["--selected", label]
    }
    root.ask("opacity", ["omarchy-menu-select", strings.t("custom.opacityPrompt")].concat(options).concat(["--"]).concat(selected))
  }

  // The rows are numbered, so two favourites that read alike are still two.
  function askRemove() {
    if (!root.favorites.length) return
    var options = []
    for (var i = 0; i < root.favorites.length; i++)
      options.push("\u{F04CE}\t" + root.favoriteLabel(root.favorites[i]) + "\t" + Commons.I18n.formatNumber(i + 1))
    root.ask("remove", ["omarchy-menu-select", strings.t("custom.removePrompt")].concat(options))
  }

  Process {
    id: askProcess

    stdout: StdioCollector {
      id: askAnswer
    }
    onExited: function(exitCode) {
      var kind = root.asking
      root.asking = ""
      if (exitCode !== 0) return
      var answer = String(askAnswer.text || "").trim()
      if (kind === "color") {
        if (!root.setCustomColor(answer)) root.tell("custom.notColor")
      } else if (kind === "opacity") {
        for (var i = 0; i < Custom.OPACITY_CHOICES.length; i++)
          if (root.percentLabel(Custom.OPACITY_CHOICES[i] / 100) === answer) root.setCustomOpacity(String(Custom.OPACITY_CHOICES[i]))
      } else if (kind === "remove") {
        var number = answer.split("\t").pop()
        for (var f = 0; f < root.favorites.length; f++)
          if (Commons.I18n.formatNumber(f + 1) === number) { root.removeFavorite(f); break }
      }
    }
  }

  // ---------------------------------------------------------------- glass

  property bool glassPending: false

  function syncGlass() {
    if (glassProcess.running) {
      root.glassPending = true
      return
    }
    root.glassPending = false
    var glass = root.applied && !!root.current && root.current.glass
    glassProcess.command = ["hyprctl", "repl", Hypr.script(glass, Palette.BLUR, Palette.IGNORE_ALPHA_FRAME, Palette.IGNORE_ALPHA_CARD)]
    glassProcess.running = true
  }

  Process {
    id: glassProcess

    stdout: StdioCollector {
      id: glassAnswer
    }
    onExited: {
      var answer = String(glassAnswer.text || "").trim()
      if (root.glassPending) {
        root.syncGlass()
        return
      }
      var available = answer !== "unblurred"
      if (available !== root.blurAvailable) {
        root.blurAvailable = available
        root.apply()
      }
    }
  }

  // Rules set at run time go with a Hyprland config reload (a theme switch
  // does one), so they are sent again after each.
  Connections {
    target: Hyprland

    function onRawEvent(event) {
      if (event.name === "configreloaded") root.syncGlass()
    }
  }

  // ---------------------------------------------------------------- menu

  function styleLabel(id) {
    return strings.t("style." + id)
  }

  function menuBlock() {
    return MenuEntry.block({
      title: strings.t("menu.title"),
      solid: root.styleLabel("solid"),
      lightGlass: root.styleLabel("light-glass"),
      darkGlass: root.styleLabel("dark-glass"),
      battery: strings.t("menu.battery"),
      update: strings.t("menu.update"),
      lock: strings.t("menu.lock"),
      custom: root.styleLabel(Palette.CUSTOM),
      use: strings.t("custom.use"),
      pick: strings.t("custom.pick"),
      enter: root.custom.color ? strings.t("custom.enterNow").arg(root.custom.color) : strings.t("custom.enter"),
      glass: strings.t("custom.glass"),
      opacity: strings.t("custom.opacityNow").arg(root.percentLabel(root.custom.opacity)),
      save: strings.t("custom.save"),
      remove: strings.t("custom.remove")
    }, root.favoriteLabels())
  }

  readonly property string menuText: menuBlock()
  onMenuTextChanged: if (root.ready) root.syncMenu()

  function syncMenu() {
    if (menuProcess.running) {
      menuRetry.restart()
      return
    }
    menuProcess.command = MenuEntry.command(root.menuPath, root.menuText)
    menuProcess.running = true
  }

  Process {
    id: menuProcess

    // The user's file is left as it is when it cannot be edited safely
    // (style/MenuEntry.js), and the rows in the menu are then out of date.
    onExited: function(exitCode) {
      if (exitCode === 3)
        console.warn("liminal: " + root.menuPath + " has one of the liminal:begin and liminal:end lines without the other; the file was left as it is. Delete what is left of Liminal's rows from it and they are written again.")
      else if (exitCode === 4)
        console.warn("liminal: " + root.menuPath + " has no opening brace; Liminal's menu rows were not added")
    }
  }

  Timer {
    id: menuRetry
    interval: 200
    onTriggered: root.syncMenu()
  }

  // The styles there are to choose from: the three, and Custom once it has
  // a colour of its own (before that it looks the same as solid).
  function choices() {
    return root.custom.color ? Palette.STYLES.concat([Palette.CUSTOM]) : Palette.STYLES
  }

  // The same choices as a prompt, for a keybinding:
  // omarchy-shell liminal menu
  function openPicker() {
    if (pickerProcess.running) return
    var options = []
    var icons = { "solid": "\u{F0764}", "light-glass": "\u{F00B5}", "dark-glass": "\u{F1854}", "custom": "\u{F03D8}" }
    var styles = root.choices()
    for (var i = 0; i < styles.length; i++)
      options.push(icons[styles[i]] + "\t" + root.styleLabel(styles[i]))
    pickerProcess.command = ["omarchy-menu-select", strings.t("menu.prompt")].concat(options)
      .concat(["--", "--selected", root.styleLabel(root.style)])
    pickerProcess.running = true
  }

  Process {
    id: pickerProcess

    stdout: StdioCollector {
      id: pickerAnswer
    }
    onExited: function(exitCode) {
      if (exitCode !== 0) return
      var picked = String(pickerAnswer.text || "").trim()
      var styles = root.choices()
      for (var i = 0; i < styles.length; i++)
        if (root.styleLabel(styles[i]) === picked) root.setStyle(styles[i])
    }
  }

  // ---------------------------------------------------------------- ipc

  ShellIpc {
    target: "liminal"

    function get(): string {
      return root.style
    }

    function set(style: string): string {
      return root.setStyle(style) ? "ok" : "unknown style; one of: " + Palette.STYLES.concat([Palette.CUSTOM]).join(", ")
    }

    function cycle(): string {
      root.setStyle(Palette.nextStyle(root.style, root.custom.color !== ""))
      return root.style
    }

    function menu(): string {
      root.openPicker()
      return "ok"
    }

    // Solid while on battery: "on" or "off".
    function battery(): string {
      return root.solidOnBattery ? "on" : "off"
    }

    function setBattery(value: string): string {
      if (value !== "on" && value !== "off" && value !== "toggle") return "one of: on, off, toggle"
      root.setSolidOnBattery(value === "toggle" ? !root.solidOnBattery : value === "on")
      return root.solidOnBattery ? "on" : "off"
    }

    // Update Automatically, after each Omarchy system update: "on" or "off".
    function autoUpdate(): string {
      return root.autoUpdate ? "on" : "off"
    }

    function setAutoUpdate(value: string): string {
      if (value !== "on" && value !== "off" && value !== "toggle") return "one of: on, off, toggle"
      root.setAutoUpdate(value === "toggle" ? !root.autoUpdate : value === "on")
      return root.autoUpdate ? "on" : "off"
    }

    // Lock Screen, Liminal's in place of Omarchy's own: "on" or "off". This
    // is the switch; it locks nothing.
    function lockScreen(): string {
      return root.lockScreen ? "on" : "off"
    }

    function setLockScreen(value: string): string {
      if (value !== "on" && value !== "off" && value !== "toggle") return "one of: on, off, toggle"
      var on = value === "toggle" ? !root.lockScreen : value === "on"
      root.setLockScreen(on)
      // With `companions` false every companion is Omarchy's, this one too.
      var settings = root.source && typeof root.source === "object" ? root.source : ({})
      if (on && settings.companions === false) return "off: companions is false in the settings"
      return on ? "on" : "off"
    }

    // The Custom style's colour, "#rrggbb", or nothing before one is picked.
    function color(): string {
      return root.custom.color
    }

    // Sets it and switches to Custom. "#abc", "aabbcc" and "#aabbcc" all do.
    function setColor(value: string): string {
      return root.setCustomColor(value) ? root.custom.color : "not a color; three or six hex digits, like #dedacf"
    }

    // Whether the custom colour is glass: "on" or "off".
    function glass(): string {
      return root.custom.glass ? "on" : "off"
    }

    function setGlass(value: string): string {
      if (value !== "on" && value !== "off" && value !== "toggle") return "one of: on, off, toggle"
      root.setCustomGlass(value === "toggle" ? !root.custom.glass : value === "on")
      return root.custom.glass ? "on" : "off"
    }

    // How see-through custom glass is asked to be, 0.35 to 1. `status` has
    // what is on screen, which is thicker where the text needed it.
    function opacity(): string {
      return String(root.custom.opacity)
    }

    // "60", "60%" or "0.6". Turns the glass on.
    function setOpacity(value: string): string {
      return root.setCustomOpacity(value) ? String(root.custom.opacity) : "a number from 35 to 100, or 0.35 to 1"
    }

    // The prompts behind the menu's rows: a colour from the screen, a colour
    // typed in, an opacity from a list.
    function pick(): string {
      root.pickColor()
      return "ok"
    }

    function enter(): string {
      root.askColor()
      return "ok"
    }

    function opacityMenu(): string {
      root.askOpacity()
      return "ok"
    }

    // The favourites, as JSON, in the order of their rows.
    function favorites(): string {
      return JSON.stringify(root.favorites)
    }

    // The place of the favourite on screen, from 0, or -1.
    function favorite(): string {
      return String(root.favoriteInUse())
    }

    function useFavorite(index: string): string {
      return root.useFavorite(Custom.parseIndex(index)) ? "ok" : "no such favorite"
    }

    // Keeps the custom look on screen as a favourite.
    function saveFavorite(): string {
      var outcome = root.saveFavorite()
      if (outcome === "none") root.tell("custom.noColor")
      else if (outcome === "full") root.tell("custom.full")
      return outcome
    }

    function removeFavorite(index: string): string {
      return root.removeFavorite(Custom.parseIndex(index)) ? "ok" : "no such favorite"
    }

    function removeFavoriteMenu(): string {
      root.askRemove()
      return "ok"
    }

    // What is on screen and why, as JSON: the tint, text colour, opacities,
    // the contrast the text keeps and what was adjusted to get it.
    function status(): string {
      var c = root.current
      return JSON.stringify({
        style: root.style,
        shown: root.shown,
        solidOnBattery: root.solidOnBattery,
        onBattery: root.onBattery,
        autoUpdate: root.autoUpdate,
        lockScreen: root.lockScreen,
        custom: root.custom,
        supported: root.supported,
        blur: root.blurAvailable,
        theme: root.theme(),
        tint: c ? c.tint : "",
        text: c ? c.ink : "",
        light: c ? c.light : false,
        opacity: c ? c.alpha : ({}),
        contrast: c ? c.contrast : 0,
        adjusted: c ? c.adjusted : []
      })
    }
  }

  // ---------------------------------------------------------------- life

  Component.onCompleted: {
    if (!root.supported) {
      console.warn("liminal: this Omarchy shell has no user theme layer to build on; the frame keeps the theme's own colours")
      return
    }
    root.userValues = root.withoutLiminal(Commons.Color.userShellValues)
    root.readSettings()
    root.ready = true
    root.apply()
    root.syncMenu()
  }

  // Unloaded: the theme's own colours back at once. The glass blur and the
  // menu rows are left as they are here, because a frame that is reloaded
  // (a plugin update, a file saved) is replaced by one that wants both, and a
  // command sent from here would land after the new frame had set them. They
  // go when Liminal has really stopped being the bar: bundle/Bundle.qml and
  // bundle/sync.sh, which also take the settings out of shell.json once the
  // plugin is removed.
  Component.onDestruction: root.restore()
}
