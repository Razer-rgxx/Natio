package kr.natio.mace;

import org.bukkit.configuration.ConfigurationSection;
import org.bukkit.configuration.file.YamlConfiguration;

import java.io.File;
import java.io.IOException;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import java.util.logging.Level;

/** 플레이어별 기록과 마지막 설정 (stats.yml). */
final class Stats {
    static final class Entry {
        String name = "?";
        int smashes, misses, bestCombo, bestScore;
        double bestDamage, bestFall;
        int[] options = Option.defaults();
    }

    enum Rank {
        SCORE("점수", "점"), DAMAGE("대미지", ""), COMBO("콤보", "연속"), FALL("높이", "칸");

        final String label, unit;

        Rank(String label, String unit) {
            this.label = label;
            this.unit = unit;
        }

        double of(Entry e) {
            return switch (this) {
                case SCORE -> e.bestScore;
                case DAMAGE -> e.bestDamage;
                case COMBO -> e.bestCombo;
                case FALL -> e.bestFall;
            };
        }

        String format(Entry e) {
            double v = of(e);
            return (this == SCORE || this == COMBO ? String.valueOf((int) v) : String.format("%.1f", v)) + unit;
        }
    }

    private final MacePractice plugin;
    private final File file;
    private final Map<UUID, Entry> entries = new HashMap<>();

    Stats(MacePractice plugin) {
        this.plugin = plugin;
        this.file = new File(plugin.getDataFolder(), "stats.yml");
        YamlConfiguration y = YamlConfiguration.loadConfiguration(file);
        for (String key : y.getKeys(false)) {
            ConfigurationSection s = y.getConfigurationSection(key);
            if (s == null) continue;
            UUID id;
            try {
                id = UUID.fromString(key);
            } catch (IllegalArgumentException ex) {
                continue;
            }
            Entry e = new Entry();
            e.name = s.getString("name", "?");
            e.smashes = s.getInt("smashes");
            e.misses = s.getInt("misses");
            e.bestCombo = s.getInt("best-combo");
            e.bestScore = s.getInt("best-score");
            e.bestDamage = s.getDouble("best-damage");
            e.bestFall = s.getDouble("best-fall");
            List<Integer> opts = s.getIntegerList("options");
            for (Option o : Option.values()) {
                int i = o.ordinal();
                if (i < opts.size() && opts.get(i) >= 0 && opts.get(i) < o.choices.length) e.options[i] = opts.get(i);
            }
            entries.put(id, e);
        }
    }

    Entry get(UUID id) {
        return entries.computeIfAbsent(id, k -> new Entry());
    }

    List<Entry> top(Rank rank, int limit) {
        return entries.values().stream()
                .filter(e -> rank.of(e) > 0)
                .sorted(Comparator.comparingDouble((Entry e) -> rank.of(e)).reversed())
                .limit(limit).toList();
    }

    void save() {
        YamlConfiguration y = new YamlConfiguration();
        entries.forEach((id, e) -> {
            ConfigurationSection s = y.createSection(id.toString());
            s.set("name", e.name);
            s.set("smashes", e.smashes);
            s.set("misses", e.misses);
            s.set("best-combo", e.bestCombo);
            s.set("best-score", e.bestScore);
            s.set("best-damage", e.bestDamage);
            s.set("best-fall", e.bestFall);
            List<Integer> opts = new ArrayList<>();
            for (int v : e.options) opts.add(v);
            s.set("options", opts);
        });
        try {
            y.save(file);
        } catch (IOException ex) {
            plugin.getLogger().log(Level.SEVERE, "기록 저장 실패", ex);
        }
    }
}
