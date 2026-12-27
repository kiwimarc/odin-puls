# ODIN Puls

Viser de seneste 112-alarmer fra Beredskabsstyrelsens ODIN.

## Kom i gang

Kræver Flutter 3.27 eller nyere.

```sh
flutter create . --org dk.kiwicomputing --platforms=android,linux
flutter test
flutter run
```

`flutter create` laver de manglende platformsfiler og lader de eksisterende være.

## Data

- Feed: `http://www.odin.dk/RSS/RSS.aspx?beredskabsID=0000` (`http`, ikke `https`). Adressen står i `lib/odin_service.dart`.
- Android tillader kun `http` til odin.dk, se `android/app/src/main/res/xml/network_security_config.xml`.
- Feedet har de seneste 20 alarmer. Appen gemmer op til 300 på telefonen.
- Teksten "Kilde: www.odin.dk/112puls" skal blive i appen.
- iOS kræver en tilsvarende undtagelse (`NSAppTransportSecurity`) i `Info.plist`.
- Webudgaven virker næppe, fordi browsere normalt blokerer opslag på tværs af domæner.
