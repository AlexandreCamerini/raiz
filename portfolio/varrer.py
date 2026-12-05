#!/usr/bin/env python3
"""raiz portfólio — varredura determinística (zero token).

Uso:
  python3 varrer.py [--raizes ~/dev ~/Projetos] [--saida ~/dev/PORTFOLIO.md]

Gera PORTFOLIO.md (humano) e .portfolio/estado.json (máquina) a partir do disco + git.
Só lê o disco. Nunca move nem apaga nada. Anotações manuais ficam em
.portfolio/notas.json ({"<pasta>": {"app": "...", "status": "ativo|dormindo|arquivado|produção",
"proximo": "...", "url": "..."}}) e têm prioridade sobre a classificação automática.
"""
import argparse, datetime as dt, json, os, re, subprocess, sys
from pathlib import Path

HOJE = dt.date.today()
IGN = {".git", "node_modules", ".venv", "venv", "build", ".build", "DerivedData", "__pycache__",
       ".dart_tool", "Pods", ".swiftpm", "dist", ".next", ".claude"}
MARCAS = {
    "CLAUDE.md": "claude", ".planning": "gsd", "railway.json": "railway", "railway.toml": "railway",
    "Dockerfile": "docker", "package.json": "node", "pubspec.yaml": "flutter",
    "pyproject.toml": "python", "requirements.txt": "python", "Package.swift": "swift",
    "capacitor.config.ts": "capacitor", "capacitor.config.json": "capacitor",
}
COPIA = re.compile(r"(backup|\.antigo|\.arquivado|-wt-|_wt_|-old|copy|cópia|-v\d+$|untitled)", re.I)


def git(p, *a):
    try:
        r = subprocess.run(["git", "-C", str(p), *a], capture_output=True, text=True, timeout=20)
        return r.stdout.strip() if r.returncode == 0 else ""
    except Exception:
        return ""


def ultima_mod(p, prof=3):
    m = 0.0
    base = len(p.parts)
    for raiz, dirs, arqs in os.walk(p):
        dirs[:] = [d for d in dirs if d not in IGN and not d.startswith(".")]
        if len(Path(raiz).parts) - base >= prof:
            dirs[:] = []
        for a in arqs:
            try:
                m = max(m, os.stat(os.path.join(raiz, a)).st_mtime)
            except OSError:
                pass
    return dt.date.fromtimestamp(m) if m else None


def analisar(p):
    d = {"pasta": p.name, "caminho": str(p), "marcas": sorted({v for k, v in MARCAS.items() if (p / k).exists()})}
    if any(x.suffix in (".xcodeproj", ".xcworkspace") for x in p.iterdir()):
        d["marcas"] = sorted(set(d["marcas"]) | {"xcode"})
    d["git"] = (p / ".git").exists()
    if d["git"]:
        rem = git(p, "remote", "get-url", "origin")
        d["remote"] = re.sub(r".*github\.com[:/]", "", rem).removesuffix(".git") or None
        d["ultimo_commit"] = git(p, "log", "-1", "--format=%cs") or None
        d["sujos"] = len([l for l in git(p, "status", "--porcelain").splitlines() if l.strip()])
        d["nao_enviados"] = int(git(p, "rev-list", "--count", "@{u}..HEAD") or 0) if d["remote"] else None
        d["branch"] = git(p, "branch", "--show-current") or None
    um = ultima_mod(p)
    d["ultima_mod"] = um.isoformat() if um else None
    ref = max(filter(None, [um, dt.date.fromisoformat(d["ultimo_commit"]) if d.get("ultimo_commit") else None]), default=None)
    d["dias"] = (HOJE - ref).days if ref else None
    return d


def classificar(itens, notas):
    por_remote = {}
    for i in itens:
        if i.get("remote"):
            por_remote.setdefault(i["remote"].lower(), []).append(i["pasta"])
    for i in itens:
        al = []
        if COPIA.search(i["pasta"]) or i["pasta"].startswith("_"):
            al.append("cópia/backup/worktree")
        if not i["git"]:
            al.append("sem git")
        elif not i.get("remote"):
            al.append("sem remote (risco de perda)")
        if i.get("sujos"):
            al.append(f"{i['sujos']} alterações não commitadas")
        if i.get("nao_enviados"):
            al.append(f"{i['nao_enviados']} commits sem push")
        irmaos = [x for x in por_remote.get((i.get("remote") or "").lower(), []) if x != i["pasta"]]
        if irmaos:
            al.append("mesmo repo que: " + ", ".join(irmaos))
        i["alertas"] = al
        dias = i["dias"]
        auto = ("arquivo" if "cópia/backup/worktree" in al else
                "ativo" if dias is not None and dias <= 14 else
                "morno" if dias is not None and dias <= 60 else "dormindo")
        n = notas.get(i["pasta"], {})
        i["status"] = n.get("status", auto)
        i["status_auto"] = auto
        for k in ("app", "proximo", "url"):
            if n.get(k):
                i[k] = n[k]
    return itens


ORDEM = ["produção", "ativo", "morno", "dormindo", "arquivo", "arquivado"]


def markdown(itens, raizes):
    L = [f"# Portfólio — {HOJE.isoformat()}", "",
         f"Gerado por `raiz/portfolio/varrer.py` a partir de {', '.join(raizes)}. Não edite à mão: "
         "anote em `.portfolio/notas.json` (app, status, próximo passo, url).", ""]
    cont = {s: sum(1 for i in itens if i["status"] == s) for s in ORDEM}
    L.append(" · ".join(f"**{s}** {n}" for s, n in cont.items() if n))
    ativos = cont.get("ativo", 0) + cont.get("produção", 0) * 0
    if cont.get("ativo", 0) > 2:
        L += ["", f"> ⚠️ {cont['ativo']} projetos ativos. Limite combinado: 2. Escolha quais dormem."]
    risco = [i for i in itens if any(a.startswith("sem remote") or "sem push" in a for a in i["alertas"])
             and i["status"] not in ("arquivo", "arquivado")]
    if risco:
        L += ["", "## Risco de perda (código só neste Mac)", ""]
        L += [f"- `{i['pasta']}` — {'; '.join(a for a in i['alertas'] if 'remote' in a or 'push' in a)}" for i in risco]
    for s in ORDEM:
        grupo = sorted([i for i in itens if i["status"] == s], key=lambda i: i["dias"] if i["dias"] is not None else 9999)
        if not grupo:
            continue
        L += ["", f"## {s.capitalize()} ({len(grupo)})", "",
              "| Pasta | App | Dias parado | Stack | Repo | Alertas | Próximo |", "|---|---|---|---|---|---|---|"]
        for i in grupo:
            L.append("| {p} | {a} | {d} | {m} | {r} | {al} | {px} |".format(
                p=f"`{i['pasta']}`", a=i.get("app", ""), d=i["dias"] if i["dias"] is not None else "?",
                m=" ".join(i["marcas"]), r=i.get("remote") or "—",
                al="; ".join(x for x in i["alertas"] if not x.startswith("cópia")) or "",
                px=i.get("proximo", "")))
    return "\n".join(L) + "\n"


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--raizes", nargs="+", default=["~/dev", "~/Projetos"])
    ap.add_argument("--saida", default="~/dev/PORTFOLIO.md")
    a = ap.parse_args()
    raizes = [Path(os.path.expanduser(r)) for r in a.raizes]
    saida = Path(os.path.expanduser(a.saida))
    meta = saida.parent / ".portfolio"
    meta.mkdir(exist_ok=True)
    notas_arq = meta / "notas.json"
    notas = json.loads(notas_arq.read_text()) if notas_arq.exists() else {}
    if not notas_arq.exists():
        notas_arq.write_text("{}\n")
    itens = []
    for r in raizes:
        if not r.is_dir():
            print(f"aviso: {r} não existe", file=sys.stderr)
            continue
        for p in sorted(r.iterdir()):
            if p.is_dir() and not p.name.startswith("."):
                itens.append(analisar(p))
    classificar(itens, notas)
    (meta / "estado.json").write_text(json.dumps({"data": HOJE.isoformat(), "itens": itens}, ensure_ascii=False, indent=1))
    saida.write_text(markdown(itens, [str(r) for r in a.raizes]))
    c = {s: sum(1 for i in itens if i["status"] == s) for s in ORDEM}
    print(f"{len(itens)} pastas → {saida} · " + " ".join(f"{s}={n}" for s, n in c.items() if n))


if __name__ == "__main__":
    main()
