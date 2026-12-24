import 'dart:async';
import 'dart:io';

/// Kullanıcıya gösterilecek hata. [detail] yalnız mağaza hatalarında dolar (ör. RC2).
class AppError implements Exception {
  const AppError(this.code, [this.detail]);
  final String code;
  final String? detail;

  bool get isOffline => code == 'offline';
  bool get isConflict => code == 'version_conflict';
  bool get isForbidden => code.startsWith('forbidden');
  bool get isSessionExpired => code == 'session_expired';
  bool get isNotFound => code == 'not_found';

  String get message {
    final text = _messages[code] ?? 'Bir şeyler ters gitti. Lütfen tekrar dene.';
    return detail == null ? text : '$text ($detail)';
  }

  @override
  String toString() => 'AppError($code)';

  static const _messages = {
    'offline': 'İnternet bağlantısı yok. Değişikliklerin bağlantı gelince gönderilecek.',
    'session_expired': 'Oturumunun süresi doldu. Lütfen yeniden giriş yap.',
    'forbidden': 'Bu işlem için yetkin yok.',
    'forbidden_role': 'Bu rolü verecek yetkin yok.',
    'forbidden_visibility': 'Görünürlüğü yalnızca rehberi oluşturan kişi değiştirebilir.',
    'forbidden_share': 'Bağlı rehberi paylaşma yetkin yok. Rehber sahibinden paylaşmasını iste.',
    'not_found': 'Bu içerik artık yok ya da erişimin kaldırılmış.',
    'version_conflict': 'Bu rehber sen düzenlerken başka biri tarafından değiştirildi.',
    'invite_invalid': 'Davet kodu geçersiz, süresi dolmuş ya da kullanım sınırına ulaşmış.',
    'plan_required': 'Bu özellik EmuYuva Aile planında.',
    'limit_members': 'Bu yuva üye sınırına ulaştı.',
    'limit_guides': 'Aktif rehber sınırına ulaştın. Arşivleyebilir ya da EmuYuva Aile\'ye geçebilirsin.',
    'limit_households': 'Oluşturabileceğin yuva sayısına ulaştın.',
    'handover_pending': 'Bu iş için zaten bekleyen bir devir isteği var.',
    'handover_resolved': 'Bu devir isteği zaten yanıtlanmış.',
    'task_closed': 'Bu iş tamamlanmış ya da iptal edilmiş; devredilemez.',
    'invalid_recipient': 'Bu kişiye devredilemez.',
    'not_member': 'Seçilen kişi bu yuvanın üyesi değil.',
    'owner_must_transfer': 'Yuva sahibi ayrılmadan önce sahipliği devretmeli ya da yuvayı silmeli.',
    'tester_no_access': 'Bu kişi rehberi göremiyor. Önce rehberi onunla paylaş.',
    'quota_exceeded': 'Bu ayki yapay zekâ hakkın doldu. Yazarak devam edebilirsin.',
    'ai_not_configured': 'Yapay zekâ servisi henüz yapılandırılmadı. Yazarak devam edebilirsin.',
    'transcription_not_configured': 'Sesten metne servisi henüz yapılandırılmadı. Yazarak devam edebilirsin.',
    'ai_failed': 'Taslak oluşturulamadı. Hakkın iade edildi; tekrar deneyebilir ya da yazarak devam edebilirsin.',
    'apple_failed': 'Apple ile bağlantı kurulamadı. Tekrar dene.',
    'over_request_rate_limit': 'Çok fazla deneme yapıldı. Biraz bekleyip tekrar dene.',
    'account_required': 'Bu özellik için önce Ayarlar\'dan yuvanı kaydet.',
    'file_too_large': 'Dosya 15 MB\'tan büyük olamaz.',
    'file_type': 'Yalnızca fotoğraf (JPG, PNG, HEIC, WebP) ve PDF eklenebilir.',
    'purchases_not_configured': 'Satın alma henüz yapılandırılmadı.',
    'purchase_unverified': 'Satın alma tamamlandı ama abonelik henüz görünmüyor. Birkaç dakika sonra "Satın alımları geri yükle"ye dokun.',
    'purchase_pending': 'Satın alma onay bekliyor. Onaylanınca abonelik açılır.',
    'purchase_already_owned': 'Bu abonelik zaten satın alınmış. "Satın alımları geri yükle"ye dokun.',
    'purchase_not_allowed': 'Bu cihazda satın almaya izin verilmiyor. Ekran Süresi ayarlarını kontrol et.',
    'purchase_network': 'Mağazaya bağlanılamadı. İnternetini kontrol edip tekrar dene.',
    'purchase_failed': 'Satın alma tamamlanamadı. Biraz sonra tekrar dene.',
    'household_has_subscription': 'Bu yuvaya zaten başka bir üyenin aboneliği bağlı.',
    'no_entitlement': 'Aktif bir EmuYuva Aile aboneliği bulunamadı.',
    'demo': 'Örnek yuvada bu işlem yapılamaz.',
  };

  /// Supabase/Postgres/ağ hatalarını tanınan kodlara çevirir.
  static AppError from(Object e) {
    if (e is AppError) return e;
    if (e is SocketException || e is TimeoutException || e is HandshakeException) return const AppError('offline');
    final text = e.toString();
    if (text.contains('Failed host lookup') || text.contains('Connection refused') || text.contains('ClientException')) {
      return const AppError('offline');
    }
    if (text.contains('JWT expired') || text.contains('refresh_token_not_found') || text.contains('Invalid Refresh Token')) {
      return const AppError('session_expired');
    }
    for (final code in _messages.keys) {
      if (text.contains(code)) return AppError(code);
    }
    if (text.contains('PGRST116')) return const AppError('not_found');
    return const AppError('unknown');
  }
}
