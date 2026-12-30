#!/usr/bin/env python3
"""Feed both caches the same dated public tiles for a fixed SF test pose."""
import argparse
import os
import subprocess as sp
import time
import urllib.request as url
from pathlib import Path
from PIL import Image

APP='com.mcmackmedia.fantasysnowfall'

class Strict(url.HTTPRedirectHandler):
    def redirect_request(self,*args):
        return None


def tiles():
    exe=Path(os.environ['GLOBE_TOOLS'])/'host/plan'
    prefixes=[
        'https://tiles.maps.eox.at/wmts/1.0.0/s2cloudless_3857/default/g',
        'https://gibs.earthdata.nasa.gov/wmts/epsg3857/best/ASTER_GDEM_Color_Index/default/GoogleMapsCompatible_Level12',
        'https://gibs.earthdata.nasa.gov/wmts/epsg3857/best/VIIRS_Black_Marble/default/2016-01-01/GoogleMapsCompatible_Level8',
    ]
    for line in sp.check_output([exe],text=True).splitlines():
        layer,z,x,y=map(int,line.split())
        if not 0<=layer<=2 or not 6<=z<=11 or layer==0 and z<8:
            raise ValueError(line)
        name=('s2-2016-' if not layer else '')+f'{layer}-{z}-{x}-{y}.tile'
        ext='jpg' if not layer else 'png'
        yield name,f'{prefixes[layer]}/{z}/{y}/{x}.{ext}',layer


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--sim')
    parser.add_argument('--android')
    parser.add_argument('--fetch',action='store_true')
    parser.add_argument('--cache',type=Path,default=Path(os.environ['GLOBE_TOOLS'])/'surface-v1')
    args=parser.parse_args()
    args.cache.mkdir(exist_ok=True)
    if args.sim:
        ios=Path(sp.check_output(['xcrun','simctl','get_app_container',args.sim,APP,'data'],text=True).strip())/'Library/Caches/surface-v1'
        ios.mkdir(parents=True,exist_ok=True)
    if args.android:
        adb=['adb','-s',args.android,'shell','-T']
        if sp.check_output(adb+['getprop','ro.kernel.qemu']).strip()!=b'1':
            raise RuntimeError('Require an emulator')
        adb+=['run-as',APP]
        sp.check_call(adb+['mkdir','-p','cache/surface-v1'])
    failed=set()
    counts=[0]*3
    for filename,path,layer in tiles():
        file=args.cache/filename
        if args.fetch and not file.exists() and layer not in failed:
            time.sleep(.18)
            try:
                request=url.Request(path,headers={'User-Agent':'ImageClient/1.0'})
                with url.build_opener(Strict).open(request,timeout=12) as response:
                    data=response.read(256*1024+1)
                    if response.status!=200 or not 0<len(data)<=256*1024:
                        raise ValueError(path)
                    file.write_bytes(data)
            except OSError as err:
                print(filename,err,flush=True)
                if getattr(err,"code",500)==429 or getattr(err,"code",500)>=500:failed.add(layer)
        if not file.exists():continue
        with Image.open(file) as im:
            if im.size!=(256,256):raise ValueError(filename)
            im.verify()
        counts[layer]+=1
        data=file.read_bytes()
        if args.sim:(ios/filename).write_bytes(data)
        if args.android:sp.run(adb+['sh','-c',f"'cat > cache/surface-v1/{filename}'"],input=data,check=True)
    print('Color, terrain, lights',counts)
    if 0 in counts: raise RuntimeError('Incomplete map fixtures')


if __name__=='__main__':
    main()
