import base64
t=open('/tmp/work/site/template.html').read()
font=base64.b64encode(open('/tmp/work/fontdl/node_modules/@fontsource-variable/plus-jakarta-sans/files/plus-jakarta-sans-latin-wght-normal.woff2','rb').read()).decode()
logo=base64.b64encode(open('/mnt/user-data/attachments/f28194a0-0bfc-591d-ac5e-2a410ddece1e/b5ab86de-image.png','rb').read()).decode()
assert '%%FONT%%' in t and '%%LOGO%%' in t
import json,os
N={'Zepto':'zepto','Toast Studios':'toast','Om Logistics':'om','geoIQ':'geoiq','Semantive':'semantive','Rapyuta Robotics':'rapyuta','Goldcast':'goldcast','NEOKRED':'neokred','ElectricPe':'electricpe','Jisr':'jisr','Cerebellum':'cerebellum','NUAGE BIZTECH':'nuage','GBL / good business lab':'gbl'}
LG={k:'data:image/png;base64,'+base64.b64encode(open('/tmp/work/logos/'+v+'.png','rb').read()).decode() for k,v in N.items()}
t=t.replace('%%LOGOS%%',json.dumps(LG)).replace('%%PHOTOS%%',open('/tmp/work/ph/photos.json').read())
t=t.replace('%%EARTH%%','data:image/jpeg;base64,'+open('/tmp/work/ph/earth.b64').read())
import base64 as _b
for _n in ['idle','look-left','look-right','notice','wave','point-down']:
    t=t.replace('%%H_'+_n+'%%','data:image/webp;base64,'+_b.b64encode(open('/tmp/work/ph/hero/'+_n+'.webp','rb').read()).decode())
out=t.replace('%%FONT%%',font).replace('%%LOGO%%',logo)
open('/tmp/work/hiresteezy-v2.html','w').write(out)
print(len(out)//1024,'KB')
