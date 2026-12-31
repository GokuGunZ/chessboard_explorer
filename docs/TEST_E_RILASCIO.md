# Test e rilascio

1. **Durante lo sviluppo**, su un ramo `feat/...` o `fix/...`: `node scripts/affected_tests.mjs`
   esegue solo i test falliti prima e quelli collegati ai file modificati.
2. **Prima di unire**: lo stesso comando con `--all`.
3. **Unione in `test`**, il ramo che raccoglie le modifiche da provare insieme.
4. **Prova sul telefono**: `node scripts/test_app.mjs` compila il ramo corrente e installa
   "Chessboard Test", accanto all'app vera e con dati separati.
5. **In `main`** entrano solo i singoli rami provati, mai `test`.
6. **Tag `vX.Y.Z` su `main`**: GitHub pubblica la release con l'APK firmato.

A ogni push su `test` GitHub esegue analisi e test e crea lo stesso APK di prova
(artefatto `chessboard-test-apk`), poi lo pubblica come pre-release `test-<numero>`: restano le
ultime tre, elencate nella pagina di download. Ha una firma diversa da quello compilato sul PC: per
passare dall'uno all'altro il telefono chiede di disinstallare, e i dati di prova si perdono.

Flutter 3.38.5, come nei workflow. Se non è nel PATH: variabile `FLUTTER`.

## Pagina di download

`site/` è pubblicata su https://gokugunz.github.io/chessboard_explorer da `deploy-site.yml`, a ogni
push su `main` che la modifica. Richiede Settings > Pages > Source: GitHub Actions. Il pulsante
principale compare solo quando esiste una release `vX.Y.Z` con `app-release.apk`.

## Firma

I workflow leggono i segreti `SIGNING_KEY_BASE64`, `KEY_STORE_PASSWORD`, `KEY_ALIAS` e
`KEY_PASSWORD`. Senza, l'APK di test usa una chiave temporanea e la release si ferma.
La chiave non va mai nella repository.
