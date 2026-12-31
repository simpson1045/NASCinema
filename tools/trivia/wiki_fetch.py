"""The Wikipedia articles of one Brooklyn Nine-Nine season, into the current folder: python wiki_fetch.py 6 sixth http://SERVER:8400"""
import json,os,subprocess,re,time,sys,urllib.request as u
def wiki(**kw):
    a=["curl","-sS","-m","60","-w","\n%{http_code}","-H","User-Agent: media-library/1.0","-G","https://en.wikipedia.org/w/api.php"]
    for k,v in dict(action="query",format="json",redirects=1,maxlag=5,**kw).items(): a+=["--data-urlencode",f"{k}={v}"]
    for n in range(6):
        time.sleep(2+n*6)
        o=subprocess.run(a,capture_output=True,text=True,encoding="utf-8").stdout.rsplit("\n",1)
        if o[-1]=="200" and '"error"' not in o[0][:60]: return json.loads(o[0])["query"]
        print("  waiting",o[-1],flush=True)
    raise SystemExit("gave up")
def text(t):
    p=list(wiki(prop="extracts",explaintext=1,titles=t)["pages"].values())[0]; return p.get("title"),p.get("extract","")
if __name__=="__main__":
    S,nth,B=int(sys.argv[1]),sys.argv[2],sys.argv[3].rstrip("/")
    # NASCINEMA_TOKEN: a sign-in for scripts (python manage_users.py token NAME, on the server).
    ask=u.Request(B+"/api/shows/7",headers={"Authorization":"Bearer "+os.environ.get("NASCINEMA_TOKEN","")})
    # the season's own list of links says what the episode pages are called
    links=[]; q=wiki(prop="links",titles="Template:Brooklyn Nine-Nine episodes",pllimit=500); links=[l["title"] for l in list(q["pages"].values())[0].get("links",[])]
    j=json.load(u.urlopen(ask)); out={}
    norm=lambda s:re.sub(r"[^a-z0-9]","",re.sub(r"\((brooklyn nine-nine|\d|pt\. ?\d)\)|pt\. ?\d|part \w+","",s.lower()))
    for e in sorted((e for e in j["episodes"] if e["season_number"]==S),key=lambda e:e["episode_number"]):
        t=e["title"]; c=[l for l in links if norm(l)==norm(t)] or [t+" (Brooklyn Nine-Nine)"]
        for l in c:
            title,x=text(l)
            if "Brooklyn Nine-Nine" in x[:600] and f"{nth} season" in x[:700]:
                out[f"{e['episode_number']}{'' if len(c)==1 else ' '+title}"]=dict(file=e["files"][0]["id"],title=t,page=title,text=x)
        print(e["episode_number"],t,"->",c,[len(v["text"]) for v in out.values() if v["title"]==t],flush=True)
    json.dump(out,open(f"b99s{S}.json","w",encoding="utf-8"),ensure_ascii=False,indent=1)
    title,x=text(f"Brooklyn Nine-Nine season {S}"); json.dump(dict(page=title,text=x),open(f"b99s{S}_season.json","w",encoding="utf-8"),ensure_ascii=False); print(title,len(x))
