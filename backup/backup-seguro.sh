#!/usr/bin/env bash
# BoniVerso — backup externo, executado apenas em ambiente privado autorizado.
set -euo pipefail
umask 077
set +x
: "${BV_DB_URL:?Configure a URL do session pooler com SSL em ambiente seguro}"
: "${BV_S3_ENDPOINT:?Configure o endpoint S3 do Supabase}"
: "${AWS_ACCESS_KEY_ID:?Configure acesso S3 autorizado}"
: "${AWS_SECRET_ACCESS_KEY:?Configure acesso S3 autorizado}"
: "${AWS_DEFAULT_REGION:?Configure a região S3}"
: "${BV_AGE_RECIPIENT:?Configure a chave PUBLICA de criptografia age}"
: "${BV_BACKUP_DIR:?Informe pasta privada fora do repositorio}"
for bin in supabase docker aws age python3 tar; do command -v "$bin" >/dev/null || { echo "Dependencia ausente: $bin"; exit 1; }; done
[[ "$BV_DB_URL" == *opzchnufngyegggkpdcn* ]] || { echo "Projeto do banco incorreto"; exit 1; }
[[ "$BV_DB_URL" == *sslmode=require* || "$BV_DB_URL" == *sslmode=verify-full* ]] || { echo "Exija SSL na conexao"; exit 1; }
[[ "$BV_S3_ENDPOINT" == "https://opzchnufngyegggkpdcn.storage.supabase.co/storage/v1/s3" || "$BV_S3_ENDPOINT" == "https://opzchnufngyegggkpdcn.supabase.co/storage/v1/s3" ]] || { echo "Endpoint S3 inesperado"; exit 1; }
[[ "$BV_AGE_RECIPIENT" == age1* ]] || { echo "Chave publica age invalida"; exit 1; }
mkdir -p "$BV_BACKUP_DIR"
dest="$(cd "$BV_BACKUP_DIR" && pwd -P)"
if git -C "$dest" rev-parse --is-inside-work-tree >/dev/null 2>&1; then echo "Pasta dentro de repositorio Git: interrompido"; exit 1; fi
# Arquivos intermediarios permanecem apenas no ambiente privado e sao removidos ao sair.
work="$(mktemp -d)"
partial=""
trap 'rm -rf -- "$work"; if [[ -n "$partial" ]]; then rm -f -- "$partial"; fi' EXIT
mkdir -p "$work/db" "$work/storage" "$work/inventory"
# Erros ficam locais; nao imprimir comandos, dados ou credenciais.
echo "Exportando banco..."
supabase db dump --db-url "$BV_DB_URL" -f "$work/db/roles.sql" --role-only >"$work/dump.log" 2>&1 || { echo "Falha na exportacao de papeis"; exit 1; }
supabase db dump --db-url "$BV_DB_URL" -f "$work/db/schema.sql" >"$work/dump.log" 2>&1 || { echo "Falha na exportacao de estrutura"; exit 1; }
supabase db dump --db-url "$BV_DB_URL" -f "$work/db/data.sql" --use-copy --data-only -x "storage.buckets_vectors" -x "storage.vector_indexes" >"$work/dump.log" 2>&1 || { echo "Falha na exportacao de dados"; exit 1; }
for f in roles schema data; do [[ -s "$work/db/$f.sql" ]] || { echo "Exportacao vazia"; exit 1; }; done
rm -f "$work/dump.log"
echo "Copiando arquivos do Storage..."
aws --endpoint-url "$BV_S3_ENDPOINT" s3api list-buckets --output json >"$work/inventory/buckets.json" 2>"$work/storage.log" || { echo "Falha na listagem S3"; exit 1; }
python3 - "$work/inventory/buckets.json" <<'PY' >"$work/buckets.txt"
import json,re,sys
b=json.load(open(sys.argv[1]))["Buckets"]
assert b, "Nenhum bucket"
for x in b:
    n=x["Name"]
    assert re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9._-]*",n) and n not in (".","..")
    print(n)
PY
while IFS= read -r bucket; do
  mkdir -p "$work/storage/$bucket"
  aws --endpoint-url "$BV_S3_ENDPOINT" s3api list-objects-v2 --bucket "$bucket" --output json >"$work/inventory/$bucket.objects.json" 2>"$work/storage.log" || { echo "Falha no inventario S3"; exit 1; }
  # Rejeitar chaves ambiguas antes de copiar.
  python3 - "$work/inventory/$bucket.objects.json" <<'PY'
import json,sys
for x in json.load(open(sys.argv[1])).get("Contents",[]):
    k=x["Key"]
    assert not k.startswith("/") and "\\" not in k and all(s not in ("",".","..") for s in k.split("/")), "Chave de objeto incompatível; revisar manualmente"
PY
  aws --endpoint-url "$BV_S3_ENDPOINT" s3 sync "s3://$bucket/" "$work/storage/$bucket/" --only-show-errors --no-progress >"$work/storage.log" 2>&1 || { echo "Falha na copia S3"; exit 1; }
  aws --endpoint-url "$BV_S3_ENDPOINT" s3api list-objects-v2 --bucket "$bucket" --output json >"$work/inventory/$bucket.after.json" 2>"$work/storage.log" || { echo "Falha na segunda listagem S3"; exit 1; }
done <"$work/buckets.txt"
rm -f "$work/storage.log" "$work/buckets.txt"
python3 - "$work" <<'PY'
import hashlib,json,pathlib,sys,datetime
root=pathlib.Path(sys.argv[1]); items=0; size=0
for p in (root/"inventory").glob("*.objects.json"):
    bucket=p.name.removesuffix(".objects.json")
    def inv(f):
        return {x["Key"]:(x["Size"],x.get("ETag"),x.get("LastModified")) for x in json.loads(f.read_text()).get("Contents",[])}
    expected=inv(p); after=inv(p.with_name(bucket+".after.json"))
    assert expected==after, "Storage mudou durante backup; repetir em janela sem escrita"
    base=root/"storage"/bucket
    actual={x.relative_to(base).as_posix():x.stat().st_size for x in base.rglob("*") if x.is_file()}
    assert actual=={k:v[0] for k,v in expected.items()}, "Inventario e copia local divergentes"
    items+=len(actual);size+=sum(actual.values())
manifest={"utc":datetime.datetime.now(datetime.timezone.utc).isoformat(),"project":"BoniVerso-RSB","storage_objects":items,"storage_bytes":size,"files":[],"restore_test":"pending"}
for f in sorted(root.rglob("*")):
    if f.is_file():
        h=hashlib.sha256()
        with f.open("rb") as handle:
            for chunk in iter(lambda:handle.read(1024*1024),b""):h.update(chunk)
        manifest["files"].append({"path":f.relative_to(root).as_posix(),"bytes":f.stat().st_size,"sha256":h.hexdigest()})
(root/"manifest.json").write_text(json.dumps(manifest,indent=2))
print(f"Inventario local conferido: {items} objetos, {size} bytes.")
PY
stamp="$(date -u +%Y%m%dT%H%M%SZ)"
out="$dest/boniverso-$stamp.tar.gz.age"
[[ ! -e "$out" ]] || { echo "Arquivo ja existe"; exit 1; }
partial="$(mktemp "$dest/.boniverso-partial.XXXXXXXX")"
tar -czf - -C "$work" . | age -r "$BV_AGE_RECIPIENT" -o "$partial"
[[ -s "$partial" ]] || { echo "Arquivo criptografado vazio"; exit 1; }
mv -- "$partial" "$out"
partial=""
echo "Backup criptografado gerado. Teste de restauracao ainda obrigatorio."
