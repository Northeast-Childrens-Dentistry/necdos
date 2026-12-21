loadTemplate("org.kde.plasma.desktop.defaultPanel")

const allPanels = panels();

for (let i = 0; i < allPanels.length; ++i) {
    const panel = allPanels[i];
    const widgets = panel.widgets();

    for (let j = 0; j < widgets.length; ++j) {
        const widget = widgets[j];

        if (widget.type === "org.kde.plasma.icontasks") {
            widget.currentConfigGroup = ["General"];

            // NECD OS taskbar: browser and practice apps first.
            widget.writeConfig("launchers", [
                "applications:google-chrome.desktop",
                "applications:necd-carestack.desktop",
                "preferred://filemanager",
                "applications:org.kde.discover.desktop"
            ]);
            widget.reloadConfig();
        }

        if (widget.type === "org.kde.plasma.kickoff") {
            widget.currentConfigGroup = ["General"];

            // App menu Favorites: practice apps and LibreOffice Writer, Calc and Impress.
            widget.writeConfig("favorites", [
                "preferred://browser",
                "applications:necd-carestack.desktop",
                "applications:org.libreoffice.LibreOffice.writer.desktop",
                "applications:org.libreoffice.LibreOffice.calc.desktop",
                "applications:org.libreoffice.LibreOffice.impress.desktop",
                "preferred://filemanager",
                "applications:org.kde.discover.desktop",
                "applications:systemsettings.desktop"
            ]);
            widget.reloadConfig();
        }
    }
}
