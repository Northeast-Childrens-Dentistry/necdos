// Kevin's layout: a floating top bar and a floating dock that fits its icons and dodges windows.
// kevcops.sh replaces @LAUNCHERS@ with the dock's pinned apps.
panels().forEach(function (p) { p.remove(); });

var top = new Panel;
top.location = "top";
top.height = 32;
top.floating = true;
top.opacity = "opaque";  // the default turns see-through when no window is maximized; on an AMD PC the background then vanished
["org.kde.plasma.kickoff", "org.kde.plasma.appmenu", "org.kde.plasma.panelspacer",
 "org.kde.plasma.marginsseparator", "com.superwhisper.pods", "org.kde.plasma.systemtray",
 "org.kde.plasma.marginsseparator", "org.kde.plasma.aiusage", "org.kde.plasma.digitalclock",
 "org.kde.plasma.showdesktop"].forEach(function (w) { top.addWidget(w); });

var dock = new Panel;
dock.location = "bottom";
dock.height = 64;
dock.floating = true;
dock.lengthMode = "fit";
dock.alignment = "center";
dock.hiding = "dodgewindows";
var tasks = dock.addWidget("org.kde.plasma.icontasks");
tasks.currentConfigGroup = ["General"];
tasks.writeConfig("launchers", "@LAUNCHERS@".split(","));
