import 'package:flutter_test/flutter_test.dart';
import 'package:lstormplayer/core/media_formats.dart';

void main() {
  group('media_formats', () {
    test('extensionOf 处理 Windows / POSIX 路径与大小写', () {
      expect(extensionOf(r'E:\下载\Movie.MKV'), 'mkv');
      expect(extensionOf('/home/u/a.rmvb'), 'rmvb');
      expect(extensionOf('noext'), '');
      expect(extensionOf('.hidden'), '');
      expect(extensionOf('trailing.'), '');
    });

    test('isMediaFile 识别视频与音频', () {
      expect(isMediaFile('a.mp4'), isTrue);
      expect(isMediaFile('a.RMVB'), isTrue);
      expect(isMediaFile('a.flac'), isTrue);
      expect(isMediaFile('a.ass'), isFalse);
      expect(isMediaFile('a.txt'), isFalse);
    });

    test('isSubtitleFile 识别字幕', () {
      expect(isSubtitleFile('x.srt'), isTrue);
      expect(isSubtitleFile('x.SSA'), isTrue);
      expect(isSubtitleFile('x.sup'), isTrue);
      expect(isSubtitleFile('x.mp4'), isFalse);
    });

    test('displayNameOf 取最后一段文件名', () {
      expect(displayNameOf(r'E:\下载\名称.mkv'), '名称.mkv');
      expect(displayNameOf('/tmp/a/b.mp4'), 'b.mp4');
      expect(displayNameOf('plain.mp4'), 'plain.mp4');
      expect(
        displayNameOf(
          'content://com.android.externalstorage.documents/document/primary%3AMovies%2F%E7%94%B5%E5%BD%B1.mkv',
        ),
        '电影.mkv',
      );
      expect(
        displayNameOf('content://media/external/video/media/12345'),
        '12345',
      );
      expect(
        displayNameOf(
          'content://com.android.externalstorage.documents/document/primary%3AMovies%2Ffoo%3Abar.mkv',
        ),
        'foo:bar.mkv',
      );
    });

    test('isPlaylistFile 识别 m3u / m3u8（含查询串与 content URI）', () {
      expect(isPlaylistFile('/tmp/list.m3u'), isTrue);
      expect(isPlaylistFile(r'C:\Users\a\LIST.M3U8'), isTrue);
      expect(isPlaylistFile('/tmp/list.m3u?token=1'), isTrue);
      expect(
        isPlaylistFile(
          'content://com.android.externalstorage.documents/document/primary%3AMovies%2Flist.m3u8',
        ),
        isTrue,
      );
      expect(isPlaylistFile('/tmp/movie.mp4'), isFalse);
      expect(isPlaylistFile('/tmp/m3u'), isFalse);
    });
  });
}
