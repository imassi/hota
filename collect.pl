#!/usr/bin/perl
# يسحب التخفيضات من مواقع المتاجر ويكتب data/deals.js و data/history.json
# يحتاج perl و curl فقط. التشغيل: perl collect.pl
use strict; use warnings; use utf8;
use JSON::PP; use POSIX qw(strftime); use FindBin;
binmode STDOUT, ':utf8'; $| = 1;

my $DATA  = "$FindBin::Bin/data";
my $UA    = 'HotaBot/0.1 (price comparison bot)';
my $DELAY = 2;                 # ثانيتان بين كل طلبين
my $MAX_STALE = 48 * 3600;     # نحذف عروض متجر لم ينجح سحبه منذ 48 ساعة
my $json  = JSON::PP->new->utf8->canonical;
my $now   = time; my $today = strftime('%Y-%m-%d', localtime $now);

sub fetch {
  my ($url) = @_;
  sleep $DELAY;
  open my $h, '-|', 'curl', '-sfL', '--compressed', '-m', 60, '-A', $UA, $url or die "curl: $!";
  local $/; my $b = <$h>; close $h;
  die "تعذر فتح $url\n" if $? || !length($b // '');
  return $b;
}
sub html { my $s = fetch(@_); utf8::decode($s); return $s }
sub clean {
  my $s = shift // '';
  $s =~ s/<[^>]+>/ /g;
  $s =~ s/&#(\d+);/chr $1/ge; $s =~ s/&#x([0-9a-f]+);/chr hex $1/gei;
  my %e = (amp=>'&', quot=>'"', rsquo=>"\x{2019}", nbsp=>' ', eacute=>'é', lt=>'<', gt=>'>');
  $s =~ s/&(\w+);/exists $e{$1} ? $e{$1} : ' '/ge;
  $s =~ s/\s+/ /g; $s =~ s/^ | $//g; return $s;
}
sub num { my $s = shift // ''; $s =~ s/[^\d.,]//g; $s =~ s/,(?=\d{3}(\D|$))//g; $s =~ tr/,/./; return $s =~ /^\d+(\.\d+)?$/ ? $s + 0 : 0 }

sub aswak {
  my @out;
  for my $p (1 .. 30) {
    my $l = $json->decode(fetch("https://aswakassalam.com/wp-json/wc/store/v1/products?on_sale=true&per_page=100&page=$p"));
    for my $d (@$l) {
      next unless $d->{is_in_stock} && $d->{type} eq 'simple';
      my $q = $d->{prices}; my $k = 10 ** ($q->{currency_minor_unit} // 2);
      push @out, { n => ucfirst lc clean($d->{name}), p => $q->{sale_price} / $k, o => $q->{regular_price} / $k,
        u => $d->{permalink}, k => join(' ', map { clean($_->{name}) } @{ $d->{categories} }) };
    }
    last if @$l < 100;
  }
  return @out;
}
sub decathlon {
  my (@out, $pages);
  for (my $p = 1; $p <= ($pages // 1) && $p <= 80; $p++) {
    my $h = html('https://www.decathlon.ma/5080-promotions' . ($p > 1 ? "?page=$p" : ''));
    $pages //= $h =~ /data-page-count="(\d+)"/ ? $1 : 1;
    while ($h =~ /<article\s+class="product-card"(.*?)<\/article>/sg) {
      my $b = $1;
      my ($u) = $b =~ /href="?([^\s">]+)/; my ($n) = $b =~ /<h2[^>]*>(.*?)<\/h2>/s;
      my ($pr) = $b =~ /current-price"\s+data-value="([\d.]+)/;
      my ($o) = $b =~ /price-before-reduction">(.*?)MAD/s;
      next unless $u && $n && $pr && $o;
      $o = clean($o); $o =~ s/[^\d.,]//g;
      my $nm = clean($n); $nm = ucfirst lc $nm if $nm eq uc $nm;
      push @out, { n => $nm, p => $pr + 0, o => num($o), u => $u, k => 'sport' };
    }
  }
  return @out;
}
sub alpha55 {
  my @out;
  for my $p (1 .. 40) {
    my $h = html('https://alpha55.ma/collections/promotion-maroc' . ($p > 1 ? "?page=$p" : ''));
    my @c = split /class="card__inner/, $h; shift @c;
    for my $b (@c) {
      my ($u, $n) = $b =~ /card__heading h5".*?<a\s+href="([^"]+)"[^>]*>(.*?)<\/a>/s or next;
      next if $b =~ /class="badge[^>]*>\s*Épuisé/;
      my ($s) = $b =~ /class="price__sale">(.*?)<\/small>/s or next;
      my ($o) = $s =~ /<s\b[^>]*>(.*?)<\/s>/s or next;
      my ($pr) = $s =~ /price-item--last">(.*?)dh/s or next;
      push @out, { n => clean($n), p => num(clean($pr)), o => num(clean($o)), u => "https://alpha55.ma$u", k => 'maison' };
    }
    last unless @c;
  }
  return @out;
}

# IKEA: صفحات العروض العامة
sub ikea {
  my @out;
  for my $p ('offers/', 'offers/limited-time-offers/', 'cat/last-chance/') {
    my $h = html("https://www.ikea.com/ma/fr/$p");
    my @c = split /(?=<a [^>]*price-module__product-link)/, $h; shift @c;
    for my $b (@c) {
      my ($n, $u) = $b =~ /^<a [^>]*aria-label="([^"]+)"[^>]*href="([^"?#]+)/ or next;
      my ($o) = $b =~ /price-module__comparison-price.*?price__sr-text">([^<]*)DH/s or next;
      my ($pr) = $b =~ /price-module__current-price.*?price__sr-text">([^<]*)DH/s or next;
      next if substr($b, 0, 4000) =~ /ikea-family-price|Prix IKEA Family/i;   # سعر خاص بالأعضاء
      push @out, { n => clean($n), p => num(clean($pr)), o => num(clean($o)), u => $u, k => 'maison' };
    }
  }
  return @out;
}
# كارفور: متجره الرسمي Bringo. ملف robots يمنع ?page= فنقرأ أول صفحة من كل قسم فقط
sub carrefour {
  my $root = '/fr_MA/stores/carrefour-hypermarket';
  my (@out, %done, %got); my $t0 = time;
  my @q = map { [$_, $_] } html("https://www.bringo.ma$root") =~ m{href="$root/([a-z0-9-]+)"}g;
  while (my $x = shift @q) {
    my ($c, $top) = @$x;
    next if $done{$c}++; last if keys %done > 160 || time - $t0 > 540;   # 9 دقائق كحد أقصى
    my $h = eval { html("https://www.bringo.ma$root/$c") }; next unless $h;
    push @q, map { [$_, $top] } $h =~ m{href="$root/([a-z0-9-]+)"}g;
    while ($h =~ /ecommerce_item\((\{.*?\}), 'select_item'\)"\s+href="([^"?]+)/gs) {
      my ($j, $u) = ($1, $2);
      $j =~ s/&quot;/"/g; $j =~ s/&#0?39;/'/g; $j =~ s/&amp;/&/g;
      my $d = eval { JSON::PP->new->decode($j) } or next;
      next unless ($d->{price} // 0) > 0 && ($d->{initial_price} // 0) > $d->{price};
      next if $got{ $u =~ /(\d+)$/ ? $1 : $u }++;   # المنتج نفسه يظهر في أكثر من قسم
      my $nm = clean($d->{item_name}); $nm =~ s/\.$//;
      push @out, { n => $nm, p => $d->{price} / 100, o => $d->{initial_price} / 100, u => "https://www.bringo.ma$u", k => "$top $c" };
    }
  }
  return @out;
}

# القسم يُستنتج من اسم المنتج وقسمه في المتجر
sub tags {
  my ($s, $d) = @_;
  my $t = lc "$d->{n} $d->{k}"; my %t;
  $t{women}  = 1 if $t =~ /\b(femmes?|lingerie|grossesse|robe|jupe|brassi[èe]re)\b/;
  $t{kids}   = 1 if $t =~ /\b(enfants?|b[ée]b[ée]s?|filles?|gar[çc]ons?|jouets?|bavoir|jeux?|puzzle|poup[ée]e)\b/;
  $t{beauty} = 1 if $t =~ /beaut|s[èe]che-cheveux|lisseur|shamp|cr[èe]me solaire|d[ée]odorant|parfum|maquill|[ée]pilat|pese-personne|soin|bijou|perles/;
  delete $t{kids} if $s eq 'I' && $t =~ /jeu \d+ p/;   # «jeu 2 portes» عند IKEA ليس لعبة
  $t{tech}   = 1 if $t =~ /multim|informatique|gaming|\btv\b|smart|[ée]couteur|casque audio|enceinte|chargeur|usb|t[ée]l[ée]phone/;
  $t{style}  = 1 if $s eq 'D';
  $t{food}   = 1 if $t =~ /cr[èe]merie|biscuiterie|fromage|[ée]picerie|boisson|surgel|charcuterie|chocolat\b/ && $s =~ /^[SC]$/ && !$t{beauty};
  $t{food}   = 1 if $s eq 'C' && !$t{beauty} && $t =~ /epicerie|boisson|laitiers|cereales|biscuits|glaces|charcuterie|marche-|gourmandises|boulangerie|magie-des-fetes/;
  $t{home}   = 1 if !$t{food} && !$t{tech} && !$t{beauty} && !$t{style} && !$t{kids};
  return [sort keys %t];
}
sub load { my ($f, $def) = @_; open my $h, '<:raw', "$DATA/$f" or return $def; local $/; my $r = eval { $json->decode(<$h>) }; die "ملف تالف: $f\n" unless $r; return $r }
sub save { my ($f, $t) = @_; open my $h, '>:raw', "$DATA/$f.tmp" or die "$f: $!"; print $h $t; close $h or die; rename "$DATA/$f.tmp", "$DATA/$f" or die "$f: $!" }

my @STORES = (
  [S => 'أسواق السلام', 'https://aswakassalam.com/', \&aswak],
  [D => 'Decathlon',    'https://www.decathlon.ma/', \&decathlon],
  [A => 'Alpha55',      'https://alpha55.ma/',       \&alpha55],
  [I => 'IKEA',         'https://www.ikea.com/ma/', \&ikea],
  [C => 'كارفور (Bringo)', 'https://www.bringo.ma/', \&carrefour],
);
my $prev = load('deals.json', { stores => {}, deals => [] });
my $hist = load('history.json', { start => $today, items => {} });
my (%stores, @deals); my $failed = 0;

for my $st (@STORES) {
  my ($id, $name, $base, $fn) = @$st;
  my @raw = eval { $fn->() }; my $err = $@;
  my (%seen, @ok);
  for my $d (@raw) {
    next if $seen{ $d->{u} }++ || index($d->{u}, $base) != 0 || !length $d->{n};
    next unless $d->{p} > 0 && $d->{o} > $d->{p};
    my $pct = int(100 * ($d->{o} - $d->{p}) / $d->{o} + 0.5);
    next if $pct < 5 || $pct > 95;       # أقل من 5% لا يهم، وأكثر من 95% غالبًا خطأ
    push @ok, { s => $id, n => $d->{n}, p => $d->{p} + 0, o => $d->{o} + 0, u => $d->{u}, t => tags($id, $d) };
  }
  my $old = $prev->{stores}{$id}; my $oldn = $old ? $old->{count} : 0;
  # سحب فاشل أو ناقص كثيرًا: نبقي العروض السابقة بتاريخها الحقيقي
  if ($err || !@ok || @ok < $oldn * 0.5) {
    $failed++; $err =~ s/\s+$//; 
    print "فشل $name (", scalar @ok, " عرض، سابقًا $oldn) $err\n";
    if ($old && $now - $old->{at} < $MAX_STALE) {
      $stores{$id} = { %$old, ok => JSON::PP::false };
      push @deals, grep { $_->{s} eq $id } @{ $prev->{deals} };
    } else { $stores{$id} = { name => $name, count => 0, at => $old ? $old->{at} : 0, ok => JSON::PP::false } }
    next;
  }
  $stores{$id} = { name => $name, count => scalar @ok, at => $now, ok => JSON::PP::true };
  print "$name: ", scalar @ok, " عرض\n";
  my $cut = strftime('%Y-%m-%d', localtime($now - 30 * 86400));
  for my $d (@ok) {
    my $h = $hist->{items}{ $d->{u} } //= { first => $today, d => {} };
    my $t = $h->{d}{$today};
    $h->{d}{$today} = $d->{p} if !defined $t || $d->{p} < $t;
    delete @{ $h->{d} }{ grep { $_ lt $cut } keys %{ $h->{d} } };
    my ($min) = sort { $a <=> $b } values %{ $h->{d} };
    $d->{low} = $min + 0 if $min < $d->{p};
    $d->{v} = 1 if $h->{first} le $cut && $min >= $d->{p} && keys %{ $h->{d} } >= 15;
    $d->{new} = 1 if $h->{first} eq $today && $hist->{start} lt $today;
    $d->{f} = $h->{first};                 # متى رأيناه أول مرة
    my %prices = map { $_ => 1 } values %{ $h->{d} };
    $d->{h} = [map { [$_, $h->{d}{$_} + 0] } sort keys %{ $h->{d} }] if keys %prices > 1;   # تاريخ الثمن إن تغيّر
    $h->{seen} = $today;
  }
  push @deals, @ok;
}
my $gone = strftime('%Y-%m-%d', localtime($now - 60 * 86400));
for (keys %{ $hist->{items} }) { delete $hist->{items}{$_} if ($hist->{items}{$_}{seen} // $today) lt $gone }

die "لم ينجح أي متجر، أبقينا الملفات كما هي\n" if $failed == @STORES;
my $out = { at => $now, stores => \%stores, deals => \@deals };
save('deals.json', $json->encode($out));
save('deals.js', 'window.HOTA=' . $json->encode($out) . ';');
save('history.json', $json->encode($hist));
print "المجموع: ", scalar @deals, " عرض\n";
