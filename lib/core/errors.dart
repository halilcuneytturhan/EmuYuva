import 'dart:async';
import 'dart:io';

/// Kullanıcıya gösterilecek, teknik kod içermeyen hata.
class AppError implements Exception {
  const AppError(this.code, [this.detail]);
  final String code;
  final String? detail;

  bool get isOffline => code == 'offline';
  bool get isConflict => code == 'version_conflict';
  bool get isForbidden => code.startsWith('forbidden');
  bool get isSessionExpired => code == 'session_expired';
  bool get isNotFound => code == 'not_found';

  String get message => _messages[code] ?? 'Bir şeyler ters gitti. Lütfen tekrar dene.';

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
    'limit_members': 'Bu yuva üye sınırına ulaştı. Daha fazla üye için EmuYuva Aile gerekir.',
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
    'invalid_credentials': 'E-posta ya da şifre hatalı.',
    'email_not_confirmed': 'E-posta adresini henüz doğrulamadın. Gelen kutunu kontrol et.',
    'weak_password': 'Şifre en az 8 karakter olmalı.',
    'email_exists': 'Bu e-posta ile zaten bir hesap var. Başka bir adres yaz.',
    'over_email_send_rate_limit': 'Çok sık e-posta istendi. Biraz bekleyip tekrar dene.',
    'over_request_rate_limit': 'Çok fazla deneme yapıldı. Biraz bekleyip tekrar dene.',
    'account_required': 'Bu özellik için önce Ayarlar\'dan yuvanı kaydet.',
    'user_exists': 'Bu e-posta ile zaten bir hesap var.',
    'file_too_large': 'Dosya 15 MB\'tan büyük olamaz.',
    'file_type': 'Yalnızca fotoğraf (JPG, PNG, HEIC, WebP) ve PDF eklenebilir.',
    'purchases_not_configured': 'Satın alma henüz yapılandırılmadı.',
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
    if (text.contains('Invalid login credentials')) return const AppError('invalid_credentials');
    if (text.contains('Email not confirmed')) return const AppError('email_not_confirmed');
    if (text.contains('already registered')) return const AppError('user_exists');
    for (final code in _messages.keys) {
      if (text.contains(code)) return AppError(code);
    }
    if (text.contains('PGRST116')) return const AppError('not_found');
    return const AppError('unknown');
  }
}
