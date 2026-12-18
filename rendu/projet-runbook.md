# Runbook d'astreinte — OréadeTrack

Machines : **adm** 192.168.56.10 (Zabbix), **n1** .11 et **n2** .12 (cluster), **VIP** 192.168.56.100 (le site). Commandes en root.

## Alerte : VIP indisponible : OreadeTrack injoignable — sévérité Haute

**Ce que ça veut dire** : le site ne répond plus sur son adresse.
**Impact client probable** : service coupé.
**Premières vérifications** :
1. Sur adm : `curl -s -m 3 http://192.168.56.100/health` → `ok`
2. Sur n1 : `pcs status` → `Online: [ n1 n2 ]`, `oreade_vip` et `oreade_nginx` en `Started`
3. Sur le nœud qui a la VIP : `systemctl status nginx` → `active (running)`
4. Sur adm : `curl -s -o /dev/null -w '%{http_code}\n' http://192.168.56.100/` → `200` (ajouté après ORE-2041 : `/health` peut dire ok alors que la page d'accueil est en erreur)
5. Sur le nœud qui a la VIP : `tail -5 /var/log/nginx/error.log` → pas de `Permission denied` ni d'erreur récente (ajouté après ORE-2041)

**Actions autorisées** sans escalade : `pcs resource enable oreade_web` (si `disabled`), `pcs resource cleanup oreade_web` (si `FAILED`).
**À ne surtout pas faire** : redémarrer les VM, lancer nginx à la main, ajouter la VIP avec `ip addr add`.
**Escalade** : responsable infra au bout de 15 minutes.

## Alerte : Cluster degrade sur {HOST.NAME} — sévérité Moyenne

**Ce que ça veut dire** : un des deux nœuds a quitté le cluster ; le site tourne sans secours.
**Impact client probable** : aucun pour l'instant.
**Premières vérifications** :
1. `pcs status` → repérer le nœud `OFFLINE` ou `standby`
2. `corosync-cfgtool -s` → liens `connected`
3. Sur le nœud absent : `systemctl status corosync pacemaker` → `active`

**Actions autorisées** sans escalade : `pcs node unstandby <nœud>`, `pcs cluster start` sur le nœud absent.
**À ne surtout pas faire** : arrêter le nœud qui marche encore, toucher au quorum.
**Escalade** : responsable infra au bout de 30 minutes.

## Alerte : Split-brain suspecte : VIP sur 0 ou 2 noeuds — sévérité Catastrophe

**Ce que ça veut dire** : aucun nœud, ou les deux, portent l'adresse du site.
**Impact client probable** : service coupé (0) ou données incohérentes (2).
**Premières vérifications** :
0. Sur adm : `arping -I enp0s8 -c 4 192.168.56.100` → une seule adresse MAC (ajouté après ORE-2042 : deux MAC = VIP en double)
1. Sur n1 et n2 : `ip -br a | grep 192.168.56.100` → savoir si c'est 0 ou 2 nœuds
2. Sur chaque nœud : `pcs status` et `corosync-cfgtool -s` → les nœuds se voient-ils ?
3. Sur chaque nœud : `nft list ruleset` → une règle bloque-t-elle n1 ↔ n2 ?

**Actions autorisées** sans escalade : cas 0 → fiche « VIP indisponible » ; cas 2 avec des nœuds qui ne se voient plus → supprimer la règle qui bloque, puis `pcs resource cleanup oreade_web` ; cas 2 alors que `pcs status` ne montre la VIP que sur **un** nœud (ajouté après ORE-2043 : elle a été posée à la main) → `ip addr del 192.168.56.100/24 dev enp0s8` sur l'autre nœud, puis `arping -U -I enp0s8 -c 2 192.168.56.100` sur le bon.
**À ne surtout pas faire** : redémarrer les deux nœuds, enlever la VIP à la main.
**Escalade** : immédiate (sous 5 minutes).

## Alerte : Bascule de la VIP detectee (n1 a gagne ou perdu la VIP) — sévérité Avertissement

**Ce que ça veut dire** : le site a changé de nœud. Il marche, mais quelque chose s'est passé.
**Impact client probable** : aucun.
**Premières vérifications** :
1. `pcs status` → noter le nœud qui porte la VIP
2. `pcs resource failcount show oreade_web` → supérieur à 0 = nginx a planté
3. `pcs constraint` → une contrainte `cli-ban` ou `cli-prefer` restée après un `move` ?

**Actions autorisées** sans escalade : `pcs resource clear oreade_web` si une contrainte est restée, puis noter l'heure et la cause.
**À ne surtout pas faire** : remettre la VIP sur l'autre nœud la nuit (deuxième coupure pour rien).
**Escalade** : aucune la nuit ; on signale le lendemain.
