import os
app = os.path.abspath(defines['app'])
files = [app]
symlinks = {'Applications': '/Applications'}
icon = os.path.join(app,'Contents/Resources/AppIcon.icns')
background = os.path.abspath('background.png')
window_rect = ((180,150),(660,420))
icon_locations = {'PodsBar.app':(178,230),'Applications':(482,230)}
icon_size = 108
text_size = 13
format = 'UDZO'
filesystem = 'HFS+'
size = '32M'
show_toolbar = False
show_sidebar = False
default_view = 'icon-view'
