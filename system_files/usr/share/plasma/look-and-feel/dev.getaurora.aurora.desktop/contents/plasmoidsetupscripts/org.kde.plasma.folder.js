applet.wallpaperPlugin = 'org.kde.image'
applet.currentConfigGroup = ["Wallpaper", "org.kde.image", "General"]
// NECD-Desktop/ is the Doodle art inside a safe margin (make-wallpapers.py --default). Fit, not
// crop, so no screen shape cuts off the logos; the cream fill matches the art's background.
applet.writeConfig("Image", "file:///usr/share/wallpapers/NECD-Desktop/")
applet.writeConfig("FillMode", 1)
applet.writeConfig("Color", "255,251,243")
applet.reloadConfig()
