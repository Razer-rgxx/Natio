package kr.natio.mace;

import net.kyori.adventure.bossbar.BossBar;
import net.kyori.adventure.text.Component;
import net.kyori.adventure.text.format.NamedTextColor;
import net.kyori.adventure.title.Title;
import org.bukkit.Location;
import org.bukkit.Material;
import org.bukkit.entity.Display;
import org.bukkit.entity.Entity;
import org.bukkit.entity.Player;
import org.bukkit.entity.TextDisplay;
import org.bukkit.util.Vector;

import java.util.ArrayList;
import java.util.List;
import java.util.concurrent.ThreadLocalRandom;

/** 한 사람의 연습 한 판. 매 틱 돌며 낙하·착지·콤보를 본다. */
final class Session {
    /** 바닐라 철퇴가 내려찍기로 치는 최소 낙하 거리. */
    private static final float SMASH_FALL = 1.5f;
    /** 이만큼 떨어지고도 못 맞히면 헛침. */
    private static final float MISS_FALL = 3f;
    private static final int COUNTDOWN = 60;
    private static final double[][] SPOTS = {{0, 0}, {-9, -4}, {9, -4}, {-6, -13}, {6, -13}};

    final MacePractice plugin;
    final Player player;
    final Arena arena;
    final Stats.Entry stats;

    private final List<Dummy> dummies = new ArrayList<>();
    private int[] opt;
    private int ticks;

    private int combo, graceUntil;
    private float fall;

    private int challengeLeft = -1, score, hits;
    private BossBar bar;

    Session(MacePractice plugin, Player player, Arena arena, Stats.Entry stats) {
        this.plugin = plugin;
        this.player = player;
        this.arena = arena;
        this.stats = stats;
    }

    boolean inChallenge() {
        return challengeLeft >= 0;
    }

    /** 지금 설정대로 아이템과 더미를 다시 깐다. */
    void apply() {
        opt = inChallenge() ? Option.challenge() : stats.options;
        plugin.kit.give(player, opt, inChallenge());
        dummies.forEach(Dummy::remove);
        dummies.clear();
        int n = Option.COUNTS[opt[Option.COUNT.ordinal()]];
        for (int i = 0; i < n; i++) {
            dummies.add(new Dummy(arena.at(SPOTS[i][0], SPOTS[i][1]),
                    opt[Option.ARMOR.ordinal()], opt[Option.MOVE.ordinal()], i * 3.7));
        }
    }

    void end() {
        if (bar != null) player.hideBossBar(bar);
        dummies.forEach(Dummy::remove);
        dummies.clear();
        // 날아가던 엔더 진주가 나간 뒤에 도로 끌고 오지 않게 치운다.
        for (Entity e : arena.world.getEntities()) {
            if (!(e instanceof Player) && Math.abs(e.getLocation().getX() - arena.cx) < 200) e.remove();
        }
    }

    void toSpawn() {
        player.setFallDistance(0);
        player.setVelocity(new Vector());
        player.teleport(arena.spawn());
        fall = 0;
        combo = 0;
    }

    void tick() {
        ticks++;
        if (!arena.contains(player.getLocation())) toSpawn();
        dummies.forEach(Dummy::tick);
        if (ticks % 10 == 0) plugin.kit.refill(player);
        trackFall();
        if (inChallenge()) tickChallenge();
    }

    private void trackFall() {
        if (!grounded()) {
            fall = Math.max(fall, player.getFallDistance());
            return;
        }
        // 치고 튀어 오르는 신호가 가는 동안 잠깐 땅에 닿은 것은 봐준다.
        if (ticks < graceUntil) return;
        if (fall >= MISS_FALL && player.getInventory().getItemInMainHand().getType() == Material.MACE) {
            stats.misses++;
            player.sendActionBar(Component.text(String.format("헛침 — %.1f칸 낙하", fall), NamedTextColor.RED));
            player.playSound(player.getLocation(), "minecraft:block.note_block.bass", 0.7f, 0.7f);
        }
        fall = 0;
        combo = 0;
    }

    @SuppressWarnings("deprecation") // 클라이언트가 보낸 값이지만 연습 표시용으로 충분하다
    private boolean grounded() {
        return player.isOnGround();
    }

    void launch() {
        if (!grounded()) return;
        Vector v = player.getVelocity();
        v.setY(launchSpeed(Option.HEIGHTS[opt[Option.HEIGHT.ordinal()]]));
        player.setVelocity(v);
        player.playSound(player.getLocation(), "minecraft:entity.breeze.jump", 0.8f, 1f);
    }

    /** 중력 0.08, 공기 저항 0.98에서 딱 height칸 올라가는 처음 속도. */
    static double launchSpeed(double height) {
        double lo = 0, hi = 3.9;
        for (int i = 0; i < 40; i++) {
            double mid = (lo + hi) / 2, y = 0;
            for (double v = mid; v > 0; v = (v - 0.08) * 0.98) y += v;
            if (y < height) lo = mid;
            else hi = mid;
        }
        return hi;
    }

    Dummy dummy(Entity e) {
        for (Dummy d : dummies) if (d.is(e)) return d;
        return null;
    }

    /** 더미를 직접 때렸을 때. 이 시점엔 낙하 거리가 아직 남아 있다. */
    void hit(Dummy d, double damage) {
        d.heal();
        float dist = player.getFallDistance();
        boolean smash = player.getInventory().getItemInMainHand().getType() == Material.MACE
                && dist > SMASH_FALL && !player.isGliding();
        popup(d.location(), damage, smash);
        if (!smash) {
            player.sendActionBar(Component.text(String.format("일반 타격 — 대미지 %.1f", damage), NamedTextColor.GRAY));
            return;
        }
        combo++;
        fall = 0;
        graceUntil = ticks + 6 + Math.min(20, player.getPing() / 50);
        stats.smashes++;
        stats.bestCombo = Math.max(stats.bestCombo, combo);
        stats.bestFall = Math.max(stats.bestFall, dist);
        boolean record = damage > stats.bestDamage;
        if (record) stats.bestDamage = damage;

        String line = String.format("내려찍기! 낙하 %.1f칸 · 대미지 %.1f (하트 %.1f개)", dist, damage, damage / 2);
        if (combo > 1) line += " · " + combo + "연속";
        if (record) line += " · 최고 대미지!";
        player.sendActionBar(Component.text(line, record ? NamedTextColor.GOLD : NamedTextColor.GREEN));

        if (inChallenge() && challengeLeft <= limit()) {
            hits++;
            score += 10 + Math.min(30, (int) dist) + 5 * (combo - 1);
            plugin.later(() -> d.moveTo(nextSpot(d.location())));
        }
    }

    /** 바로 다음 타로 이어 갈 만한 4~9칸 옆. */
    private Location nextSpot(Location from) {
        ThreadLocalRandom r = ThreadLocalRandom.current();
        double limit = arena.radius - 6;
        double a = r.nextDouble(Math.PI * 2), len = r.nextDouble(4, 9);
        double x = from.getX() - arena.cx - 0.5 + Math.cos(a) * len, z = from.getZ() - 0.5 + Math.sin(a) * len;
        // 벽 밖이면 안쪽으로 접는다.
        if (Math.abs(x) > limit) x = Math.signum(x) * (2 * limit - Math.abs(x));
        if (Math.abs(z) > limit) z = Math.signum(z) * (2 * limit - Math.abs(z));
        return arena.at(x, z);
    }

    private void popup(Location at, double damage, boolean smash) {
        TextDisplay t = arena.world.spawn(at.add(0, 2.4, 0), TextDisplay.class, x -> {
            x.setPersistent(false);
            x.setBillboard(Display.Billboard.CENTER);
            x.text(Component.text(String.format("%.1f", damage), smash ? NamedTextColor.GOLD : NamedTextColor.WHITE));
        });
        plugin.getServer().getScheduler().runTaskLater(plugin, t::remove, 25);
    }

    private int limit() {
        return plugin.challengeSeconds * 20;
    }

    void toggleChallenge() {
        if (inChallenge()) {
            stopChallenge();
            player.sendMessage(Component.text("도전을 그만뒀습니다.", NamedTextColor.GRAY));
            return;
        }
        challengeLeft = limit() + COUNTDOWN;
        score = 0;
        hits = 0;
        bar = BossBar.bossBar(Component.text("준비"), 1f, BossBar.Color.YELLOW, BossBar.Overlay.PROGRESS);
        player.showBossBar(bar);
        toSpawn();
        apply();
    }

    private void stopChallenge() {
        challengeLeft = -1;
        player.hideBossBar(bar);
        bar = null;
        apply();
    }

    private void tickChallenge() {
        int limit = limit();
        if (challengeLeft > limit && (challengeLeft - limit) % 20 == 0) {
            title(String.valueOf((challengeLeft - limit) / 20), "", NamedTextColor.YELLOW);
            player.playSound(player.getLocation(), "minecraft:block.note_block.hat", 1f, 1f);
        } else if (challengeLeft == limit) {
            title("시작!", "", NamedTextColor.GREEN);
            player.playSound(player.getLocation(), "minecraft:block.note_block.pling", 1f, 1.5f);
        }
        if (challengeLeft <= limit) {
            bar.progress((float) challengeLeft / limit);
            bar.name(Component.text(String.format("%d초 · %d점 · %d회", (challengeLeft + 19) / 20, score, hits)));
        }
        if (challengeLeft-- > 0) return;

        boolean record = score > stats.bestScore;
        if (record) stats.bestScore = score;
        plugin.stats.save();
        stopChallenge();
        title(score + "점", record ? "최고 기록!" : "최고 " + stats.bestScore + "점", NamedTextColor.GOLD);
        player.sendMessage(Component.text(String.format("도전 끝: %d점, 내려찍기 %d회 (최고 %d점)",
                score, hits, stats.bestScore), NamedTextColor.GOLD));
        player.playSound(player.getLocation(), "minecraft:ui.toast.challenge_complete", 0.7f, 1f);
    }

    private void title(String main, String sub, NamedTextColor c) {
        player.showTitle(Title.title(Component.text(main, c), Component.text(sub, NamedTextColor.WHITE)));
    }
}
