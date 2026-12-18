# Post-mortem — ORE-2042 (split-brain du 18/12/2026)

Post-mortem sans coupable : on cherche ce que l'environnement a permis, pas qui s'est trompé.

## 1. Résumé
Le 18/12 à 10:19:54, une règle de pare-feu sur n2 a coupé la communication de Corosync entre les deux nœuds. Chacun s'est cru seul et a pris la VIP : le site a été servi par deux machines en même temps pendant environ 8 minutes. Le retrait de la règle a tout réparé.

## 2. Impact
- **Durée** : environ 8 minutes (10:19:54 → 10:28:09).
- **Périmètre** : tout le service OréadeTrack. Deux adresses MAC répondaient pour la VIP 192.168.56.100.
- **Visibilité client** : le site répondait toujours, mais les clients tombaient soit sur n1, soit sur n2. Avec une application qui enregistre des données, elles auraient été réparties sur deux serveurs, donc incohérentes.

## 3. Chronologie

| Heure | Événement | Source |
|---|---|---|
| 10:19:54 | Règle `nft` (table `panne`) appliquée sur n2 : UDP 5405 bloqué vers et depuis n1 | sortie de `date` sur n2 |
| 10:20:14 | Alerte « Dégradation du cluster sur n2 » | Zabbix |
| 10:20:15 | Alerte « Split-brain suspecte : VIP sur 0 ou 2 noeuds » (Catastrophe) | Zabbix |
| 10:20:27 | Alerte « Dégradation du cluster sur n1 » | Zabbix |
| 10:25:08 | n1 : `Online: [ n1 ]`, `OFFLINE: [ n2 ]`, `oreade_vip Started n1`, nœud 2 `disconnected` | `pcs status`, `corosync-cfgtool -s` sur n1 |
| 10:25:13 | n2 : `Online: [ n2 ]`, `OFFLINE: [ n1 ]`, `oreade_vip Started n2`, nœud 1 `disconnected` | `pcs status`, `corosync-cfgtool -s` sur n2 |
| ~10:26 | Deux adresses MAC répondent pour la VIP (n1 et n2) | `arping` depuis adm |
| ~10:27 | Cause trouvée : table `panne` avec 2 règles `drop` sur UDP 5405 | `nft list ruleset` sur n2 |
| 10:27:56 | Table supprimée sur n2 | `nft delete table inet panne` |
| 10:28:09 | `Online: [ n1 n2 ]`, VIP et nginx sur n1 seulement | `pcs status` sur n1 |
| ~10:29 | Une seule adresse MAC pour la VIP | `arping` depuis adm |

## 4. Cause racine
- **Cause déclenchante** : la règle de pare-feu sur n2, qui bloquait le port de Corosync (UDP 5405).
- **Cause racine** : un cluster à 2 nœuds **sans arbitre et sans fencing**. Quand les nœuds ne se voient plus, rien n'empêche chacun de démarrer les ressources.

**Les cinq pourquoi :**
1. Pourquoi le site était-il servi par deux nœuds ? Parce que n1 et n2 portaient tous les deux la VIP.
2. Pourquoi les deux l'ont-ils prise ? Parce que chacun croyait l'autre mort.
3. Pourquoi le croyaient-ils ? Parce que les messages de Corosync ne passaient plus : une règle `nft` les bloquait sur n2.
4. Pourquoi un nœud isolé a-t-il le droit de démarrer seul ? Parce que le cluster est réglé en `two_node`, avec `no-quorum-policy=ignore` et stonith désactivé : aucun nœud ne perd le quorum, et aucun ne peut éteindre l'autre.
5. Pourquoi ce réglage ? Parce que le lab n'a que deux nœuds, sans troisième voix (qdevice) ni matériel de fencing : c'était le seul moyen de faire marcher le cluster à deux au TP2.

## 5. Détection
Zabbix a vu le problème **20 secondes** après le début (« Split-brain suspecte » à 10:20:15), grâce à ma sonde `cluster.vip.local` sur chaque nœud. La sonde « VIP indisponible » est restée verte : le site répondait.

## 6. Ce qui a bien ou mal fonctionné
- **Bien** : l'alerte split-brain est arrivée vite, avec la bonne gravité. Le runbook m'a menée en 3 commandes à la cause (`ip -br a`, `corosync-cfgtool -s`, `nft list ruleset`).
- **Mal** : le contrôle du site restait vert, donc sans le déclencheur split-brain, on n'aurait rien vu. La règle de pare-feu n'était tracée nulle part. Et le cluster n'a aucun mécanisme pour éviter le split-brain, il ne fait que le subir.

## 7. Actions correctives

| # | Action | Propriétaire | Échéance |
|---|---|---|---|
| 1 | Ajouter un arbitre de quorum (`corosync-qdevice` sur adm), pour qu'un nœud isolé perde le quorum et arrête ses ressources | équipe infrastructure | 2 semaines |
| 2 | Activer le fencing (stonith) et repasser `no-quorum-policy` à `stop` | équipe infrastructure | 1 mois |
| 3 | Gérer le pare-feu des nœuds avec Ansible, avec une règle qui autorise toujours UDP 5405 entre n1 et n2 | équipe infrastructure | 2 semaines |
| 4 | **Non technique** : toute modification du pare-feu d'un nœud du cluster passe par une demande de changement, relue par un deuxième admin et annoncée à l'astreinte | responsable exploitation | tout de suite |
| 5 | Ajouter une alerte Zabbix sur l'état des liens Corosync (`corosync-cfgtool -s`) | équipe exploitation | 1 semaine |

## 8. Leçons
Dans un cluster à deux nœuds, une simple coupure réseau entre eux suffit à créer un split-brain, s'il n'y a ni arbitre ni fencing. La haute disponibilité ne se limite pas à « avoir deux serveurs » : il faut aussi décider qui a le droit de servir quand ils ne se voient plus. Et il faut surveiller depuis l'extérieur (adm) que la VIP n'est portée que par **un seul** nœud.
