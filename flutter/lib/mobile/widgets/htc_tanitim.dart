// HTC tanıtım şeridi: ana ekranda (bağlantı sayfası) HTC'nin kendi ürünlerini sırayla gösterir.
// Üçüncü parti reklam SDK'sı YOKTUR (uygulama AGPL; kapalı kaynak kod gömülmez). Ağdan bir şey
// indirilmez, izleme yapılmaz; dokununca tanıtım sayfası tarayıcıda açılır. Bağlantı sırasında
// görünmez (yalnız bu sayfada).
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

class _Tanitim {
  final IconData ikon;
  final String baslik;
  final String metin;
  final String bolum;
  const _Tanitim(this.ikon, this.baslik, this.metin, this.bolum);
}

const String _htcSite = 'https://htcyazilim.com/';

const List<_Tanitim> _tanitimlar = [
  _Tanitim(Icons.account_balance_wallet_outlined, 'Ön Muhasebe',
      'Stok, cari, fatura, kasa ve banka tek yerde.', 'on-muhasebe'),
  _Tanitim(Icons.restaurant_menu, 'Adisyon',
      'Masadan mutfağa, mutfaktan kasaya; sipariş kaybolmaz.', 'adisyon'),
  _Tanitim(Icons.receipt_long_outlined, 'E-Fatura',
      'Tedarikçi faturası iki kez yazılmaz: bir kez onaylarsınız.',
      'e-fatura'),
  _Tanitim(Icons.point_of_sale, 'Hızlı Satış',
      'Barkod okut, ödemeyi seç, bitti. Kasa akşam tutar.', 'hizli-satis'),
  _Tanitim(Icons.storefront_outlined, 'E-ticaret',
      'Pazaryerleri tek panelde; sipariş, stok ve fatura bir arada.',
      'eticaret'),
  _Tanitim(Icons.campaign_outlined, 'Dijital Reklam',
      'Sosyal medya hesabınız, ajans tutmadan düzenli.', 'dijital-reklam'),
  _Tanitim(Icons.insights_outlined, 'Gelişmiş Raporlama',
      'Günü kapatan rakamlar sabah masanızda.', 'raporlama'),
];

class HtcTanitim extends StatefulWidget {
  const HtcTanitim({Key? key}) : super(key: key);

  @override
  State<HtcTanitim> createState() => _HtcTanitimState();
}

class _HtcTanitimState extends State<HtcTanitim> {
  static const Duration _sure = Duration(seconds: 7);
  int _sira = 0;
  Timer? _zamanlayici;

  @override
  void initState() {
    super.initState();
    _sira = DateTime.now().minute % _tanitimlar.length;
    _zamanlayici = Timer.periodic(_sure, (_) {
      if (!mounted) return;
      setState(() => _sira = (_sira + 1) % _tanitimlar.length);
    });
  }

  @override
  void dispose() {
    _zamanlayici?.cancel();
    super.dispose();
  }

  Future<void> _ac(_Tanitim t) async {
    final adres = Uri.parse('$_htcSite#${t.bolum}');
    try {
      await launchUrl(adres, mode: LaunchMode.externalApplication);
    } catch (_) {
      // Tarayıcı açılamazsa sessizce geç; şerit uygulamayı durdurmaz.
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = _tanitimlar[_sira];
    final tema = Theme.of(context);
    final vurgu = tema.colorScheme.primary;
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 4),
      child: Material(
        color: tema.cardColor,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => _ac(t),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 400),
              child: Row(
                key: ValueKey<int>(_sira),
                children: [
                  Icon(t.ikon, color: vurgu, size: 30),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('HTC ${t.baslik}',
                            style: tema.textTheme.titleSmall
                                ?.copyWith(fontWeight: FontWeight.bold)),
                        const SizedBox(height: 2),
                        Text(t.metin,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: tema.textTheme.bodySmall),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text('İncele ›',
                      style: TextStyle(
                          color: vurgu, fontWeight: FontWeight.w600)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
