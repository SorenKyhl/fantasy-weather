"""Build each miniature city from its four-view fit.

Repeated windows and tiny street details share baked patches. Only the
landmarks, skyline, relief and moving parts need to carry triangles.
"""
from cities_north import buffalo, chicago, denver, seattle
from cities_south import miami, nola, phoenix, sanantonio
from town import Town


CITIES = {
    'buffalo': buffalo, 'chicago': chicago, 'denver': denver, 'miami': miami,
    'nola': nola, 'phoenix': phoenix, 'sanantonio': sanantonio, 'seattle': seattle,
}


def model(guide):
    kit = Town(guide)
    CITIES[kit.name](kit)
    return kit.finish()
