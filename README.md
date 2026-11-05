# EscolaApp

Agenda diária e lançamento de horas, em Flutter, usando a API do SchoolSchedule.

- **Agenda:** horários do dia por semana, com ajuste, inclusão e exclusão.
- **Lançamentos:** horas extras e faltas por mês, com o saldo.

## Executar

```
flutter pub get
flutter run
```

O app usa o servidor `http://177.44.248.76:8000`. Para usar outro:

```
flutter run --dart-define=API_URL=http://localhost:8000
```

No Android e no iOS, tráfego HTTP sem TLS só é liberado para o IP acima. Outro
servidor sem HTTPS precisa ser incluído em
`android/app/src/main/res/xml/network_security_config.xml` e em
`ios/Runner/Info.plist`.

## Testes

```
flutter test
```
