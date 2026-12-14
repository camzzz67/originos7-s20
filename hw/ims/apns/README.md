# APN des opérateurs français

Fichier `apns-conf.xml` à fusionner dans celui du système vivo. Il ne remplace
pas le fichier existant : il le complète, sinon le roaming perd ses APN.

**Ce qui est écrit** : uniquement les APN data (`type="default,supl"`). Les
valeurs sont celles publiées par les opérateurs et reprises dans la plupart des
ROMs.

**Ce qui n'est pas écrit** : les APN MMS. Le proxy et le port MMS dépendent de
l'offre et changent. Un APN MMS faux envoie un MMS vers un proxy mort, et
l'échec est silencieux. Le gabarit est en commentaire dans le fichier : à
remplir avec les réglages de l'opérateur, pas avec une valeur devinée.

## Vérifier sur l'appareil

```sh
adb shell content query --uri content://telephony/carriers \
  --projection name:apn:mcc:mnc:type:numeric
```

Puis :

```sh
adb shell dumpsys telephony.registry | grep -i -E 'apn|data'
adb logcat -b radio -d | grep -i apn
```

## Injecter

```sh
# dans l'arbre extrait, après sauvegarde
cp out/product/etc/apns-conf.xml out/product/etc/apns-conf.xml.orig
python3 - <<'PY'
# fusion naïve : insère les <apn> avant </apns>
PY
```

Ou plus simplement : ouvrir les deux fichiers et copier les lignes `<apn>` une
par une. Il y en a huit.
