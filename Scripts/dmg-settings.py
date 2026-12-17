# Evaluated by dmgbuild. Positions are icon centers in Finder points.
app = defines["app"]
files = [app]
symlinks = {"Applications": "/Applications"}
icon = app + "/Contents/Resources/AppIcon.icns"
background = defines["background"]
window_rect = ((180, 160), (600, 350))
icon_locations = {"wdrive.app": (153, 154), "Applications": (447, 154)}
icon_size = 112
text_size = 13
# Let Finder handle extensions. Setting FinderInfo here invalidates the signed bundle.
show_toolbar = False
show_status_bar = False
show_pathbar = False
show_sidebar = False
format = "UDZO"
