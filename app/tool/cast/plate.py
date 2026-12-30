"""Read the colored Paper plates in a common coordinate system.

The foreground mask only sets the measurements and the recovery texture.
No source image or cutout enters the mesh, its UVs or its material.
"""
from pathlib import Path

import numpy as np
from scipy import ndimage

from cards import Card
from fit import regions


def matte(rgb, portrait=False):
    # The untextured margins are accurate samples of the paper stock.
    n = max(3,len(rgb)//28)
    edges = np.concatenate([rgb[:n,:n],rgb[:n,-n:]]).reshape(-1,3)
    ground = np.median(edges,axis=0)
    delta = np.max(abs(rgb-ground),axis=-1)
    threshold = max(19,min(38,10+np.percentile(np.max(abs(edges-ground),axis=1),99)))
    labels,count = ndimage.label(delta > threshold)
    coverage = np.bincount(labels.ravel())/labels.size
    keep = coverage > .00011
    keep[0] = False
    solid = keep[labels]
    if portrait:
        # The portraits are continuous busts. The bolt and the heart of
        # the flower are yellow surrounded by almost the same yellow.
        # Their highlights close the rim. Use only exterior connected sky.
        solid = labels == (1+np.argmax(coverage[1:]))
        closed = ndimage.binary_closing(solid,iterations=3)
        solid |= closed
        return ground,ndimage.binary_fill_holes(solid)
    # Keep real open spaces through the model, close only the pinholes.
    voids,_ = ndimage.label(~solid)
    mask = solid | ((np.bincount(voids.ravel())/solid.size < .0014)[voids])
    return ground,mask


class Plate(Card):
    """Units in the design tables refer to a 310 point square proof."""
    def __init__(self, folder, name, art, title):
        super().__init__(folder,name,art,title)
        assert self.width == self.height
        self.ground,self.mask = matte(self.pixels[:,:,:3],art.startswith('a_'))
        if art == 'a_bolt':
            # The cowlick has a specular outline against nearly identical
            # yellow. Its two outside edges bound the strike on each row.
            for row in self.mask[:int(.215*self.height)]:
                span = np.flatnonzero(row)
                if len(span):
                    row[span[0]:span[-1]+1] = True
        self.top = self.bounds(self.mask)[1]
        self.bottom = self.bounds(self.mask)[3]
        self.scale = (self.bottom-self.top)/2
        self.d = self.width/310
        self.notes.update(unit=self.scale/self.d,foot=self.bottom/self.d,
                          ground=''.join(f'{int(v):02x}' for v in self.ground))

    def part(self,key,tint,x,y,w,h,z,d,rounding=None):
        a = self.d
        rect = tuple(a*r for r in (x,y,w,h))
        self.add(key,tint,rect,z*a,d*a,None if rounding is None else a*rounding)

    def pair(self,key,tint,x,y,w,h,z,d):
        for i,sign in enumerate((-1,1)):
            self.part(key+str(i),tint,155+sign*x,y,w,h,z,d)

    def bounds_at(self,mask,x,y,w,h,limit=8):
        """Find the component in a measured window nearest its center."""
        a = self.d
        x0,y0,x1,y1 = (max(0,round(i*a)) for i in (x-w,y-h,x+w,y+h))
        options = []
        for area,left,top,right,bottom in regions(mask[y0:y1,x0:x1],int(limit*a*a)):
            mid = np.array([x0+(left+right)/2,y0+(top+bottom)/2])/a
            axes = np.array([right-left,bottom-top])/(2*a)
            cost = np.linalg.norm((mid-[x,y])/[w,h])-.26*area/(w*h*a*a)
            options.append((cost,(*mid,*axes)))
        if not options:
            raise ValueError(f'No feature at {x},{y} in {self.art}')
        return min(options)[1]

    def width_at(self,y):
        x = np.flatnonzero(self.mask[round(y*self.d)])
        return (x[0]+x[-1]+1)/(2*self.d),(x[-1]-x[0]+1)/(2*self.d)

    def fallback(self,path):
        from PIL import Image
        # Preserve the original plate within the silhouette for the WebP.
        alpha = ndimage.gaussian_filter(self.mask.astype(float),.84)
        rgba = np.concatenate((self.pixels[:,:,:3],(255*alpha)[...,None]),axis=2)
        Image.fromarray(np.uint8(np.rint(rgba))).save(Path(path))
