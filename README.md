# Claude Kolay Kurulum

Diski dolu Windows bilgisayara Claude Code kurar. Sonra Claude, bilgisayarında yer açmana yardım eder.

<a href="https://github.com/OrcunSamiTandogan/claude-kolay-kurulum/releases/latest/download/claude-kolay-kurulum.cmd"><img src="assets/indir.svg" alt="Buraya tıkla, indir" width="440"></a>

1. **İndir.** Yukarıdaki mavi düğmeye tıkla.
2. **Çift tıkla.** İndirilenler klasöründeki `claude-kolay-kurulum` dosyasına çift tıkla ve bekle. Birkaç dakika sürebilir.
3. **Soruları geç, giriş yap.** Siyah pencerede ilk seferde İngilizce sorular çıkar:
   - Renk sorusu (`text style`): **Enter**'a bas.
   - Giriş sorusu (`login`): **Enter**'a bas, açılan tarayıcıda Claude hesabınla gir.
   - `Press Enter to continue`: **Enter**'a bas.
   - `Trust this folder?`: önce **aşağı ok** tuşuna bas, `Yes, I trust this folder` seçilince **Enter**'a bas.

Sonra Claude kendiliğinden işe başlar. Sen de ona Türkçe yazabilirsin.

Ücretli bir Claude hesabı gerekir (Pro, Max veya Team gibi). Ücretsiz hesapta Claude Code çalışmaz.

## Windows uyarı verirse

Bu dosya imzasız, o yüzden uyarı çıkması normal. Dosyayı yalnızca bu sayfadan indirdiysen devam et.

- **Tarayıcı indirmeyi durdurursa:** indirilen dosyanın yanındaki **...** işaretine tıkla, **Sakla** (ya da **Koru**), sonra **Yine de sakla** de.
- **Mavi "Windows bilgisayarınızı korudu" penceresi:** **Ek bilgi** yazısına, sonra **Yine de çalıştır** düğmesine tıkla.
- **"Yayımcı doğrulanamadı" penceresi:** **Çalıştır** de.
- **"Akıllı Uygulama Denetimi engelledi" yazarsa:** bu dosya o bilgisayarda çalışmaz. Windows korumasını kapatma, aşağıdaki resmî yolu kullan.

**Resmî yol:** Başlat'a tıkla, `PowerShell` yaz, Enter'a bas. Şu satırı yapıştırıp Enter'a bas:

```powershell
irm https://claude.ai/install.ps1 | iex
```

Bitince şunu yapıştır:

```powershell
& "$env:USERPROFILE\.local\bin\claude.exe" "Bilgisayarımda yer aç, sonra Claude Desktop uygulamasını kur. Silmeden önce bana sor."
```

## Neyi siler, neyi silmez

- Yer yetmezse **Geri Dönüşüm Kutusu'nu kalıcı olarak boşaltır**. İçinde lazım olan bir şey varsa önce geri al.
- Yarım kalmış kendi kurulum dosyasını siler. Başka hiçbir şeyi silmez.
- C: diski doluysa bilgisayarın içindeki D: diskine kurabilir. Oraya kurulan Claude Code kendini güncellemez.
- Claude açıldıktan sonra bir şey silmek isterse önce sana sorar. Anlamadığın şeye evet deme.

Claude boş bir ekranla açılırsa şunu yaz: `Bilgisayarımda yer aç, sonra Claude Desktop'u kur.`
Pencereyi kapattıysan aynı dosyaya tekrar çift tıkla.

Bu proje resmî değildir, Anthropic ile bağlantısı yoktur.

---

## For developers

Unofficial, not affiliated with Anthropic. One self-contained file, [`claude-kolay-kurulum.cmd`](claude-kolay-kurulum.cmd): a short batch header plus embedded Windows PowerShell 5.1.

- Runs the official `https://claude.ai/install.ps1`, then starts `claude` with a Turkish first prompt in `%USERPROFILE%\ClaudeKolayKurulum`. Permission prompts stay on. No telemetry, no credential handling, no admin rights.
- The installer needs about three times the size of `claude.exe` at its peak (about 1 GB). Below that, or when an install runs out of space, the script empties the Recycle Bin of the profile drive and tries again, at most two attempts there.
- If that drive is still too full, one attempt goes to another internal NTFS drive, D: first, in `<drive>:\ClaudeKolayKurulum`. This works by giving only the installer process a different `USERPROFILE`. That copy runs with `DISABLE_AUTOUPDATER=1`, and keeps its settings on that drive if the profile drive has less than 200 MB free. USB, network, optical and non-NTFS drives are skipped.
- The network is checked before anything is deleted, and again after each failed install.
- Tests run on GitHub Actions with the real installer, real drives and a real Recycle Bin: [`tests`](tests). `CKK_LOAD_ONLY=1` loads the functions without running them and exists only for the tests.
- To uninstall, follow the [official steps](https://code.claude.com/docs/en/setup#uninstall-claude-code), and delete the `ClaudeKolayKurulum` folders.

MIT license.
