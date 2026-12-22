applet.wallpaperPlugin = 'org.kde.image'
applet.currentConfigGroup = ["Wallpaper", "org.kde.image", "General"]
// NECD-Desktop/ is the Doodle art inside a safe margin, one image per screen shape
// (make-wallpapers.py in necd-wallpapers). Fit, not crop, so an unusual screen shape letterboxes instead of cutting.
applet.writeConfig("Image", "file:///usr/share/wallpapers/NECD-Desktop/")
applet.writeConfig("FillMode", 1)
applet.writeConfig("Color", "255,251,243")
applet.reloadConfig()
