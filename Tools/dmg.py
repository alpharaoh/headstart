# Layout of the disk image window, read by dmgbuild. Values passed with -D arrive in `defines`.
format = "UDZO"
filesystem = "HFS+"
files = [defines["app"]]  # noqa: F821
symlinks = {"Applications": "/Applications"}
icon = defines["icon"]  # noqa: F821
background = defines["background"]  # noqa: F821

window_rect = ((240, 200), (660, 420))
default_view = "icon-view"
show_status_bar = show_tab_view = show_toolbar = show_pathbar = show_sidebar = False
icon_size = 128
text_size = 13
icon_locations = {"Headstart.app": (180, 205), "Applications": (480, 205)}
