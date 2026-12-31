pragma ComponentBehavior: Bound
pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common

Singleton {
    id: root

    property var translations: ({})
    property var generatedTranslations: ({})
    property var activeTranslations: ({})
    readonly property var _languageNames: ({
        "ar_SA": "العربية",
        "de_DE": "Deutsch",
        "en_US": "English",
        "es_419": "Español (Latinoamérica)",
        "fr_FR": "Français",
        "he_HE": "עברית",
        "hi_IN": "हिन्दी",
        "id_ID": "Bahasa Indonesia",
        "it_IT": "Italiano",
        "ja_JP": "日本語",
        "kl_GL": "Kalaallisut",
        "ko_KR": "한국어",
        "pt_BR": "Português (Brasil)",
        "ru_RU": "Русский",
        "tr_TR": "Türkçe",
        "uk_UA": "Українська",
        "vi_VN": "Tiếng Việt",
        "zh_CN": "简体中文"
    })
    property var availableLanguages: Object.keys(_languageNames)
    property var availableGeneratedLanguages: []
    property var allAvailableLanguages: {
        const combined = new Set([...root.availableLanguages, ...root.availableGeneratedLanguages]);
        return Array.from(combined).sort();
    }
    property bool isScanning: scanLanguagesProcess.running
    property bool isLoading: false
    property bool ready: false
    property string loadedLanguageCode: ""
    property int _loadGeneration: 0
    property string _activeLoadLocale: ""
    property bool _reloadQueued: false
    property bool _languagesScanned: false
    property bool _generatedScanned: false
    property var _pendingTranslations: ({})
    property var _pendingGeneratedTranslations: ({})
    property var _pendingPluginTranslations: ({})
    property bool _pendingTranslationsReady: false
    property bool _pendingGeneratedReady: false
    property bool _pendingPluginsReady: false
    property string translationKeepSuffix: "/*keep*/"
    property string translationsDir: Quickshell.shellPath("translations")
    property string generatedTranslationsDir: Directories.shellConfig + "/translations"
    // A plugin, and a hub widget, keeps the strings only it shows in its own translations/ folder: they arrive and
    // leave with it. Joined so a re-read manifest doesn't reload the language.
    readonly property var pluginTranslationDirs: Object.keys(Plugins.manifests).sort().map(id => Plugins.path(id, "translations"))
        .concat((CustomWidgets.widgets ?? []).map(w => `${w.dirPath}/translations`).sort())
    readonly property string pluginTranslationKey: root.pluginTranslationDirs.join("\n")

    property string languageCode: {
        var configLang = Config.options?.language?.ui ?? "auto";

        if (configLang !== "auto")
            return configLang;

        return Qt.locale().name;
    }
    // Names of days and months follow the language the shell speaks; formats tied to the region (12 or 24 hours, the
    // first day of the week, a numeric date) stay with the system's `Qt.locale()`, as on macOS.
    readonly property var locale: Qt.locale(root.languageCode)
    // The catalogue that serves languageCode: the exact one, else one for the same language
    // (es_MX reads the Spanish catalogue), else none and the English source.
    readonly property string catalogLocale: {
        const code = root.languageCode;
        const all = root.allAvailableLanguages;
        if (all.includes(code))
            return code;
        const language = code.split(/[_.@-]/)[0].toLowerCase();
        return all.find(locale => locale.split("_")[0].toLowerCase() === language) ?? code;
    }

    TranslationScanner {
        id: scanLanguagesProcess
        translationsDir: root.translationsDir
        onLanguagesScanned: (languages) => {
            root._languagesScanned = true;
            root.availableLanguages = [...languages];
        }
    }

    TranslationScanner {
        id: scanGeneratedLanguagesProcess
        translationsDir: root.generatedTranslationsDir
        onLanguagesScanned: (languages) => {
            root._generatedScanned = true;
            root.availableGeneratedLanguages = [...languages];
        }
    }

    onCatalogLocaleChanged: {
        print("[Translation] Language changed to", root.languageCode, "using", root.catalogLocale);
        root.reloadLanguage();
    }

    onAvailableLanguagesChanged: {
        root.reloadLanguage();
    }

    onAvailableGeneratedLanguagesChanged: {
        root.reloadLanguage();
    }

    onPluginTranslationKeyChanged: {
        root.reloadLanguage();
    }

    function reloadLanguage() {
        const locale = root.catalogLocale;
        if (!locale)
            return;
        if (root.isLoading) {
            root._reloadQueued = true;
            return;
        }

        const generation = ++root._loadGeneration;
        root.isLoading = true;
        root._activeLoadLocale = locale;
        root._pendingTranslations = {};
        root._pendingGeneratedTranslations = {};
        root._pendingPluginTranslations = {};
        root._pendingTranslationsReady = false;
        root._pendingGeneratedReady = false;
        root._pendingPluginsReady = false;
        translationFileView.beginLoad(locale, generation);
        generatedTranslationFileView.beginLoad(locale, generation);
        pluginTranslationReader.beginLoad(locale, generation);
    }

    // Catalogues are flat maps of translated strings. Preserve their identity
    // when a scan returns the same content, regardless of file key order.
    // Every tr() binding depends on activeTranslations, so publishing an
    // identical object would unnecessarily invalidate the entire shell.
    function sameCatalogue(a: var, b: var): bool {
        const keys = Object.keys(a);
        if (keys.length !== Object.keys(b).length)
            return false;
        for (const key of keys) {
            if (!Object.prototype.hasOwnProperty.call(b, key) || a[key] !== b[key])
                return false;
        }
        return true;
    }

    function finishLoad(locale) {
        if (!root._pendingTranslationsReady || !root._pendingGeneratedReady || !root._pendingPluginsReady)
            return;

        if (locale === root.catalogLocale) {
            const combined = Object.assign({}, root._pendingGeneratedTranslations, root._pendingPluginTranslations);
            const primary = root._pendingTranslations;
            for (const key in primary) {
                if (primary[key])
                    combined[key] = primary[key];
            }

            if (!root.sameCatalogue(root.translations, primary))
                root.translations = primary;
            if (!root.sameCatalogue(root.generatedTranslations, root._pendingGeneratedTranslations))
                root.generatedTranslations = root._pendingGeneratedTranslations;
            if (!root.sameCatalogue(root.activeTranslations, combined))
                root.activeTranslations = combined;
            root.loadedLanguageCode = locale;
            root.ready = true;
        } else {
            root._reloadQueued = true;
        }

        root.isLoading = false;
        root._activeLoadLocale = "";

        if (root._reloadQueued || root.loadedLanguageCode !== root.catalogLocale) {
            root._reloadQueued = false;
            Qt.callLater(root.reloadLanguage);
        }
    }

    function acceptTranslations(locale, generation, data, generated) {
        if (generation !== root._loadGeneration || locale !== root._activeLoadLocale)
            return;

        if (generated) {
            root._pendingGeneratedTranslations = data;
            root._pendingGeneratedReady = true;
        } else {
            root._pendingTranslations = data;
            root._pendingTranslationsReady = true;
        }

        root.finishLoad(locale);
    }

    TranslationReader {
        id: translationFileView
        translationsDir: root.translationsDir
        onContentLoaded: (locale, generation, data) => {
            root.acceptTranslations(locale, generation, data, false);
        }
    }

    TranslationReader {
        id: generatedTranslationFileView
        translationsDir: root.generatedTranslationsDir
        isGenerated: true
        onContentLoaded: (locale, generation, data) => {
            root.acceptTranslations(locale, generation, data, true);
        }
    }

    // One plugin after the other. English is the source text, so there is nothing to read for it; a plugin that
    // doesn't speak this language fails its read and the next one goes on.
    FileView {
        id: pluginTranslationReader
        property var queue: []
        property var merged: ({})
        property string locale: ""
        property int generation: 0
        printErrors: false

        function beginLoad(locale, generation) {
            pluginTranslationReader.locale = locale;
            pluginTranslationReader.generation = generation;
            pluginTranslationReader.merged = {};
            pluginTranslationReader.queue = locale === "en_US" ? [] : root.pluginTranslationDirs.slice();
            pluginTranslationReader.next();
        }

        function next() {
            const dir = pluginTranslationReader.queue.shift();
            if (dir === undefined) {
                pluginTranslationReader.path = "";
                if (pluginTranslationReader.generation !== root._loadGeneration || pluginTranslationReader.locale !== root._activeLoadLocale)
                    return;
                root._pendingPluginTranslations = pluginTranslationReader.merged;
                root._pendingPluginsReady = true;
                root.finishLoad(pluginTranslationReader.locale);
                return;
            }
            const target = `${dir}/${pluginTranslationReader.locale}.json`;
            if (pluginTranslationReader.path === target)
                pluginTranslationReader.reload();
            else
                pluginTranslationReader.path = target;
        }

        onLoaded: {
            try {
                Object.assign(pluginTranslationReader.merged, JSON.parse(text()));
            } catch (e) {
                console.log("[Translation] Failed to load a plugin's translations:", e);
            }
            Qt.callLater(pluginTranslationReader.next);
        }
        onLoadFailed: error => Qt.callLater(pluginTranslationReader.next)
    }

    function tr(text) {
        // Special cases
        if (!text) return "";
        var key = text.toString();
        if (!root?.activeTranslations?.hasOwnProperty(key))
            return key;
        
        // Normal cases
        var translation = root.activeTranslations[key] || key;
        if (translation.endsWith(root.translationKeepSuffix)) {
            translation = translation.substring(0, translation.length - root.translationKeepSuffix.length).trim();
        }
        return translation;
    }

    // A label that may end in a number or a size ("Focus workspace 3", "Shrink column 10%", "Column width 800 px"): its own key first, else
    // its words with %1 where the number stands, so one key covers every number.
    function trLabel(text) {
        const key = String(text ?? "")
        if (!key || root?.activeTranslations?.hasOwnProperty(key)) return root.tr(key)
        const numbered = key.match(/^(.+ )(\d+(?:%| px)?)$/)
        return numbered ? root.tr(numbered[1] + "%1").arg(numbered[2]) : key
    }

    function languageDisplayName(locale) {
        if (root._languageNames[locale] !== undefined)
            return root._languageNames[locale];
        // A language made with Gemini, or added by hand: the name Qt has for it in its own language.
        const own = String(Qt.locale(locale).nativeLanguageName ?? "");
        return own.length > 0 ? own.charAt(0).toUpperCase() + own.slice(1) : locale;
    }

    component TranslationScanner: Process {
        id: translationScanner
        required property string translationsDir
        signal languagesScanned(var languages)

        // -L: a package may link the folder or its files.
        command: ["find", "-L", translationScanner.translationsDir, "-maxdepth", "1", "-type", "f", "-name", "*.json", "-printf", "%f\\n"]
        running: false

        stdout: StdioCollector {
            id: languagesCollector
            onStreamFinished: {
                const output = languagesCollector.text ?? "";
                const files = output.trim().length > 0
                    ? output.trim().split('\n').map(f => f.trim().replace(/\.json$/, "")).filter(f => f.length > 0)
                    : [];
                translationScanner.languagesScanned(files);
            }
        }

        onExited: (exitCode, exitStatus) => {
            if (exitCode !== 0) {
                translationScanner.languagesScanned(["en_US"]);
            }
        }
    }

    Timer {
        id: scanDefer
        interval: 600
        repeat: false
        onTriggered: {
            scanLanguagesProcess.running = true
            scanGeneratedLanguagesProcess.running = true
        }
    }

    // Windows wait on ready: a catalogue that never loads (empty language code) would keep them from ever opening.
    Timer {
        interval: 2000
        running: Config.ready && !root.ready
        onTriggered: root.ready = true
    }

    Connections {
        target: Config
        function onReadyChanged() {
            if (Config.ready) {
                scanDefer.start()
                if (root.catalogLocale && !root.isLoading && root.loadedLanguageCode !== root.catalogLocale)
                    root.reloadLanguage()
            }
        }
    }
    // Settings' own window first asks for a string after Config is ready: no change comes, and without the scan the
    // base catalogue was never read there (only plugins' strings were translated).
    Component.onCompleted: {
        if (Config.ready) {
            scanDefer.start()
            if (root.catalogLocale && !root.isLoading && root.loadedLanguageCode !== root.catalogLocale)
                root.reloadLanguage()
        }
    }

    component TranslationReader: FileView {
        id: translationReader
        required property string translationsDir
        property string requestedLocale: ""
        property int requestedGeneration: 0
        property bool isGenerated: false
        signal contentLoaded(string locale, int generation, var data)
        printErrors: false

        function beginLoad(locale, generation) {
            translationReader.requestedLocale = locale;
            translationReader.requestedGeneration = generation;
            translationReader.reread();
        }

        function reread() { // Proper reload in case the file was incorrect before
            const langs = translationReader.isGenerated ? root.availableGeneratedLanguages : root.availableLanguages;
            const scanned = translationReader.isGenerated ? root._generatedScanned : root._languagesScanned;
            if ((scanned || translationReader.requestedLocale === "en_US") && !(langs ?? []).includes(translationReader.requestedLocale)) {
                translationReader.path = "";
                translationReader.contentLoaded(translationReader.requestedLocale, translationReader.requestedGeneration, {});
                return;
            }
            const target = `${translationReader.translationsDir}/${translationReader.requestedLocale}.json`;
            if (translationReader.path === target)
                translationReader.reload();
            else
                translationReader.path = target;
        }
        path: ""

        onLoaded: {
            var textContent = "";
            try {
                textContent = text();
                var jsonData = JSON.parse(textContent);
                translationReader.contentLoaded(translationReader.requestedLocale, translationReader.requestedGeneration, jsonData);
            } catch (e) {
                console.log("[Translation] Failed to load translations:", e);
                translationReader.contentLoaded(translationReader.requestedLocale, translationReader.requestedGeneration, {});
            }
        }
        onLoadFailed: error => {
            translationReader.contentLoaded(translationReader.requestedLocale, translationReader.requestedGeneration, {});
        }
    }
}
