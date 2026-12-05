import 'package:flutter_test/flutter_test.dart';
import 'package:jeden_z_dziesieciu/voice/answer_matcher.dart';

LocalVerdict v(String answer, String heard) => AnswerMatcher.judge(answer, heard).verdict;

void main() {
  group('normalizacja', () {
    test('małe litery, bez polskich znaków i interpunkcji', () {
      expect(AnswerMatcher.tokens('Łódź, «Żółć»!'), ['lodz', 'zolc']);
    });
    test('liczebniki słownie → cyfry', () {
      expect(AnswerMatcher.tokens('tysiąc dziewięćset trzydziestym ósmym'), ['1938']);
      expect(AnswerMatcher.tokens('dwadzieścia trzy'), ['23']);
      expect(AnswerMatcher.tokens('sto dwadzieścia'), ['120']);
      expect(AnswerMatcher.tokens('dwa tysiące dwadzieścia cztery'), ['2024']);
      expect(AnswerMatcher.tokens('trzy czwarte'), ['3', '4']);
      expect(AnswerMatcher.tokens('dziewiętnasty wiek'), ['19', 'wiek']);
    });
    test('piątek nie jest liczbą', () {
      expect(AnswerMatcher.tokens('w piątek'), ['piatek']);
    });
    test('cyfry rzymskie w wariancie odpowiedzi', () {
      expect(AnswerMatcher.alternatives('Karol III'), anyElement(equals(['karol', '3'])));
    });
  });

  group('dobre odpowiedzi', () {
    test('dokładnie', () => expect(v('Robinson Kruzoe', 'Robinson Kruzoe'), LocalVerdict.correct));
    test('odmiana – nazwisko w dopełniaczu', () {
      expect(v('Adam Mickiewicz', 'Adama Mickiewicza'), LocalVerdict.correct);
      expect(v('Hansa Klossa', 'Hans Kloss'), LocalVerdict.correct);
      expect(v('W Szwecji', 'Szwecja'), LocalVerdict.correct);
      expect(v('Z Indii', 'Indie'), LocalVerdict.correct);
    });
    test('samo nazwisko', () {
      expect(v('Adam Mickiewicz', 'Mickiewicz'), LocalVerdict.correct);
      expect(v('Adam Mickiewicz', 'Mickiewicza'), LocalVerdict.correct);
    });
    test('literówki z rozpoznawania mowy', () {
      expect(v('Robinson Kruzoe', 'robinson kruzo'), LocalVerdict.correct);
      expect(v('Hejnał mariacki', 'hejnal mariacki'), LocalVerdict.correct);
      expect(v('Na płotek', 'na plotke'), LocalVerdict.correct);
    });
    test('liczby: cyfry i słownie', () {
      expect(v('W 1938 roku', 'w tysiąc dziewięćset trzydziestym ósmym'), LocalVerdict.correct);
      expect(v('W 1938 roku', '1938'), LocalVerdict.correct);
      expect(v('120', 'sto dwadzieścia'), LocalVerdict.correct);
      expect(v('2 razy (1930, 1950)', 'dwa razy'), LocalVerdict.correct);
      expect(v('3/4', 'trzy czwarte'), LocalVerdict.correct);
    });
    test('wiek – rzymskie i słownie', () {
      expect(v('XIX (19)', 'dziewiętnasty wiek'), LocalVerdict.correct);
      expect(v('XIX (19)', 'XIX'), LocalVerdict.correct);
    });
    test('warianty w nawiasie i po "lub"', () {
      expect(v('Autochton lub tubylec', 'tubylec'), LocalVerdict.correct);
      expect(v('fermata lub korona', 'korona'), LocalVerdict.correct);
      expect(v('Grenada/Granada', 'Granada'), LocalVerdict.correct);
      expect(v('«Co w duszy gra» («Soul»)', 'soul'), LocalVerdict.correct);
    });
    test('tak / nie', () {
      expect(v('TAK (jedyna to 2)', 'tak'), LocalVerdict.correct);
      expect(v('NIE (w Kalifornii)', 'nie'), LocalVerdict.correct);
      expect(v('Tak, od 1945 roku', 'no tak'), LocalVerdict.correct);
    });
  });

  group('złe odpowiedzi', () {
    test('cisza', () => expect(v('Adam Mickiewicz', ''), LocalVerdict.wrong));
    test('inna osoba', () => expect(v('Adam Mickiewicz', 'Juliusz Słowacki'), LocalVerdict.wrong));
    test('inny kraj', () {
      expect(v('W Szwecji', 'w Norwegii'), LocalVerdict.wrong);
      expect(v('Austria', 'Australia'), isNot(LocalVerdict.correct));
    });
    test('zła liczba', () {
      expect(v('W 1938 roku', 'tysiąc dziewięćset trzydziestym dziewiątym'), LocalVerdict.wrong);
      expect(v('120', 'sto dwanaście'), LocalVerdict.wrong);
      expect(v('XIX (19)', 'osiemnasty'), LocalVerdict.wrong);
    });
    test('tak zamiast nie', () {
      expect(v('NIE (w Kalifornii)', 'tak'), LocalVerdict.wrong);
      expect(v('TAK', 'nie'), LocalVerdict.wrong);
    });
  });

  group('niepewne → AI', () {
    test('częściowa zgodność', () {
      expect(v('Płynna masa czekoladowa do oblewania', 'czekolada do oblewania'), LocalVerdict.uncertain);
    });
    test('synonim spoza danych nie jest uznany lokalnie', () {
      expect(v('Monarcha brytyjski (obecnie król Karol III)', 'król Karol'), isNot(LocalVerdict.wrong));
    });
    test('fallback bez AI', () {
      final r = AnswerMatcher.judge('Płynna masa czekoladowa do oblewania', 'czekolada do oblewania');
      expect(r.fallbackCorrect, isA<bool>());
    });
  });
}
