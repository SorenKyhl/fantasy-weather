"""Build the orthographic construction sheet before lifting it into a mesh.

The transparent sources determine the camera, size, color boundaries and
individual silhouettes. The profile thicknesses are art direction, since a
single product shot cannot tell us the hidden depth of a toy.
"""
from pathlib import Path
import json

import numpy as np

from fit import read, regions
from guides import sheet, fit


class Card:
    def __init__(self, folder, name, art, title):
        self.name, self.art, self.title = name, art, title
        self.pixels = read(folder/(art+'.png'))
        self.r, self.g, self.b, self.alpha = self.pixels.transpose(2,0,1)
        self.mask = self.alpha>134
        self.pieces = regions(self.mask,128)
        self.height,self.width = self.mask.shape
        self.cx = self.width/2
        _,self.top,_,self.bottom = self.bounds(self.mask)
        self.scale = (self.bottom-self.top)/2
        self.layers = []
        self.corners = {}
        self.notes = {}

    @staticmethod
    def bounds(mask):
        y,x = np.where(mask)
        return list(map(int, (x.min(),y.min(),x.max()+1,y.max()+1)))

    def regions(self, mask, minimum=1200):
        return [a[1:] for a in regions(mask & self.mask,minimum)]

    def box(self, name, color, bounds, z, depth, corner=None):
        """Input and side dimensions are in source pixels, z faces the eye."""
        x0,y0,x1,y1 = bounds
        return self.add(name,color,((x0+x1)/2,(y0+y1)/2,(x1-x0)/2,(y1-y0)/2),
                        z,depth,corner)

    def add(self, name, color, rect, z, depth, corner=None):
        x,y,w,h = rect
        front = ((x-self.cx)/self.scale,(self.bottom-y)/self.scale,w/self.scale,h/self.scale)
        self.layers.append((name,front,(z/self.scale,depth/self.scale),color))
        if corner is not None:
            self.corners[name] = corner/self.scale
        return front

    def save(self, folder):
        folder.mkdir(parents=True,exist_ok=True)
        target = folder/(self.name+'.svg')
        sheet(target,self.title,self.layers,self.corners,self.notes)
        forms = fit(target)
        assert len(forms)==len(self.layers)
        meta = dict(name=self.name,art=self.art,forms=forms,
                    camera=[self.cx/self.width,self.bottom/self.height,self.scale/self.height],
                    corners=self.corners,notes=self.notes)
        (folder/(self.name+'.json')).write_text(json.dumps(meta,indent=2)+'\n')
        return meta
