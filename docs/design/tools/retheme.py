# Usage: cd docs/design && uv run python tools/retheme.py archive/screens_original screens   (reads tokens.css from cwd; one-off script, historical)
import re, os, sys
src, dst = sys.argv[1], sys.argv[2]; os.makedirs(dst, exist_ok=True)
M = {'F2F2F3':'text','1CC29F':'brand','9A9EA6':'text-2','16171A':'bg','B4B7BE':'icon','1F2024':'surface',
'33353B':'border-strong','FFFFFF':'on-accent','0B1F1A':'on-brand','5FDDBF':'brand-hover','26282D':'surface-2',
'FF8A5B':'neg','27292E':'surface-2','2F7F6A':'av-sage','2E4BA8':'av-blue','2C2E33':'border','2A2C31':'border',
'1C1D21':'nav','B34F7A':'av-rose','6E727A':'text-3','3A5BD9':'av-sky','7A4A2E':'av-terracotta','4A4D55':'disabled',
'DCE4FF':'on-accent','FF6B6B':'danger','8C9098':'text-3','3A3D44':'surface-3','34363C':'surface-3','2F6B55':'av-sage',
'FFE3D2':'on-accent','D4F5E8':'on-accent','6B6F78':'text-3','B7792B':'av-sand','8A5CD6':'av-peach','2F7FA0':'av-mint',
'5B3FA0':'av-peach','8A3A5C':'av-rose','FF9C94':'danger','C9443F':'danger-solid','5C2F2B':'danger-border',
'2A1E1C':'danger-soft','1B1C1F':'surface'}
tok = open('tokens.css', encoding='utf-8').read()
miss=set()
for f in sorted(os.listdir(src)):
    t = open(os.path.join(src,f), encoding='utf-8').read()
    def rep(m):
        k=m.group(1).upper()
        if k in M: return 'var(--%s)'%M[k]
        miss.add(k); return m.group(0)
    t = re.sub(r'#([0-9A-Fa-f]{6})\b', rep, t)
    t = t.replace("font-family: 'Lato'", "font-family: 'Inter'").replace("'Lato','Helvetica Neue',sans-serif", "'Inter',system-ui,sans-serif")
    t = t.replace('<helmet>', '<helmet>\n<style>'+tok+'</style>', 1)
    open(os.path.join(dst,f),'w',encoding='utf-8').write(t)
print('unmapped', miss); 
