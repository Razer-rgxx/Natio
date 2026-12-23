package kr.natio.mace;

import net.kyori.adventure.text.Component;
import net.kyori.adventure.text.format.NamedTextColor;
import org.bukkit.Bukkit;
import org.bukkit.Difficulty;
import org.bukkit.GameMode;
import org.bukkit.NamespacedKey;
import org.bukkit.Registry;
import org.bukkit.World;
import org.bukkit.WorldCreator;
import org.bukkit.attribute.Attribute;
import org.bukkit.attribute.AttributeInstance;
import org.bukkit.command.Command;
import org.bukkit.command.CommandSender;
import org.bukkit.entity.LivingEntity;
import org.bukkit.entity.Player;
import org.bukkit.plugin.java.JavaPlugin;
import org.bukkit.potion.PotionEffect;

import java.io.File;
import java.io.IOException;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.UUID;
import java.util.logging.Level;

public final class MacePractice extends JavaPlugin {
    private static final List<String> SUBS = List.of("입장", "나가기", "메뉴", "도전", "기록", "순위");
    private static Attribute maxHealth;

    World world;
    Stats stats;
    Vault vault;
    Kit kit;
    int challengeSeconds;
    boolean blockCommands;
    private int radius;

    private final Map<UUID, Session> sessions = new HashMap<>();
    /** 청크를 기다리는 사람과 맡아 둔 칸. */
    private final Map<UUID, Integer> entering = new HashMap<>();
    private final Set<Integer> built = new HashSet<>();

    /** 1.21.2에서 generic.max_health가 max_health로 바뀌어 둘 다 찾는다. */
    static AttributeInstance maxHealth(LivingEntity e) {
        if (maxHealth == null) {
            maxHealth = Registry.ATTRIBUTE.get(NamespacedKey.minecraft("max_health"));
            if (maxHealth == null) maxHealth = Registry.ATTRIBUTE.get(NamespacedKey.minecraft("generic.max_health"));
        }
        return e.getAttribute(maxHealth);
    }

    @Override
    public void onEnable() {
        saveDefaultConfig();
        radius = Math.clamp(getConfig().getInt("arena-radius", 30), 16, 48);
        challengeSeconds = Math.clamp(getConfig().getInt("challenge-seconds", 60), 10, 600);
        blockCommands = getConfig().getBoolean("block-commands", true);
        String name = getConfig().getString("world", "mace_practice");
        if (Bukkit.getWorlds().stream().limit(1).anyMatch(w -> w.getName().equals(name))) {
            getLogger().severe("config.yml의 world가 기본 월드입니다. 전용 이름으로 바꿔 주세요.");
            getServer().getPluginManager().disablePlugin(this);
            return;
        }
        world = new WorldCreator(name).generator(new Arena.VoidGenerator()).generateStructures(false).createWorld();
        if (world == null) {
            getLogger().severe("연습장 월드를 만들지 못했습니다.");
            getServer().getPluginManager().disablePlugin(this);
            return;
        }
        world.setDifficulty(Difficulty.NORMAL); // 평화로움이면 더미가 사라진다
        world.setStorm(false);

        stats = new Stats(this);
        vault = new Vault(new File(getDataFolder(), "saved"));
        kit = new Kit(this);
        getServer().getPluginManager().registerEvents(new Listeners(this), this);
        getServer().getScheduler().runTaskTimer(this,
                () -> new ArrayList<>(sessions.values()).forEach(Session::tick), 1, 1);
        // /reload 뒤에도 짐을 못 받은 사람이 없게
        for (Player p : Bukkit.getOnlinePlayers()) if (vault.has(p.getUniqueId())) giveBack(p, true);
    }

    @Override
    public void onDisable() {
        for (Session s : new ArrayList<>(sessions.values())) {
            drop(s.player);
            giveBack(s.player, true);
        }
        if (stats != null) stats.save();
    }

    Session session(Player p) {
        return sessions.get(p.getUniqueId());
    }

    void later(Runnable r) {
        getServer().getScheduler().runTask(this, r);
    }

    void openMenu(Session s) {
        if (s.inChallenge()) say(s.player, "도전 중에는 설정을 바꿀 수 없습니다.", NamedTextColor.RED);
        else s.player.openInventory(new Menu(s).getInventory());
    }

    void enter(Player p) {
        if (session(p) != null) {
            say(p, "이미 연습 중입니다. /철퇴 나가기", NamedTextColor.RED);
            return;
        }
        if (entering.containsKey(p.getUniqueId())) return;
        int slot = 0;
        while (used(slot)) slot++;
        Arena arena = new Arena(world, slot, radius);
        entering.put(p.getUniqueId(), slot);
        arena.load().whenComplete((ok, err) -> {
            entering.remove(p.getUniqueId());
            if (!isEnabled() || !p.isOnline()) return;
            if (err != null) {
                getLogger().log(Level.SEVERE, "연습장 청크를 불러오지 못했습니다", err);
                say(p, "연습장을 준비하지 못했습니다.", NamedTextColor.RED);
                return;
            }
            enter(p, arena);
        });
    }

    private void enter(Player p, Arena arena) {
        if (p.isDead()) return;
        if (vault.has(p.getUniqueId())) {
            // 지난번에 못 돌려준 짐이 있으면 덮어쓰지 않는다.
            say(p, "맡아 둔 짐을 아직 돌려받지 못했습니다. 관리자에게 알려 주세요.", NamedTextColor.RED);
            return;
        }
        p.closeInventory();
        p.leaveVehicle();
        try {
            vault.store(p);
        } catch (IOException | RuntimeException ex) {
            getLogger().log(Level.SEVERE, p.getName() + "의 짐을 저장하지 못해 입장을 막았습니다", ex);
            say(p, "짐을 저장하지 못해 입장할 수 없습니다.", NamedTextColor.RED);
            return;
        }

        if (built.add(arena.slot)) arena.build();
        if (!p.teleport(arena.spawn())) {
            try {
                vault.discard(p.getUniqueId());
            } catch (IOException ex) {
                getLogger().log(Level.WARNING, "임시 파일 삭제 실패", ex);
            }
            say(p, "지금은 이동할 수 없습니다.", NamedTextColor.RED);
            return;
        }
        for (PotionEffect e : new ArrayList<>(p.getActivePotionEffects())) p.removePotionEffect(e.getType());
        p.setGameMode(GameMode.ADVENTURE);
        p.setAllowFlight(false);
        p.setHealth(maxHealth(p).getValue());
        p.setFoodLevel(20);
        p.setFireTicks(0);
        p.setFallDistance(0);
        p.setPlayerTime(6000, false);
        p.getInventory().setHeldItemSlot(0);

        Stats.Entry e = stats.get(p.getUniqueId());
        e.name = p.getName();
        Session s = new Session(this, p, arena, e);
        sessions.put(p.getUniqueId(), s);
        s.apply();
        say(p, "깃털로 뛰어올라 철퇴로 내려찍으세요. 별: 설정 · 시계: 도전 · /철퇴 나가기", NamedTextColor.GREEN);
    }

    private boolean used(int slot) {
        return entering.containsValue(slot) || sessions.values().stream().anyMatch(s -> s.arena.slot == slot);
    }

    void leave(Player p) {
        if (session(p) == null) {
            say(p, "연습 중이 아닙니다.", NamedTextColor.RED);
            return;
        }
        drop(p);
        giveBack(p, true);
    }

    /** 판만 접는다. 짐은 giveBack으로 따로 돌려준다. */
    void drop(Player p) {
        Session s = sessions.remove(p.getUniqueId());
        if (s == null) return;
        s.end();
        stats.save();
    }

    void giveBack(Player p, boolean teleport) {
        try {
            p.closeInventory();
            vault.restore(p, teleport);
        } catch (Exception ex) {
            getLogger().log(Level.SEVERE, p.getName() + "의 짐을 돌려주지 못했습니다. 파일은 saved 폴더에 남아 있습니다", ex);
            say(p, "짐을 돌려주지 못했습니다. 관리자에게 알려 주세요.", NamedTextColor.RED);
        }
    }

    boolean isOwnCommand(String name) {
        Command c = getCommand("mace");
        String bare = name.startsWith("macepractice:") ? name.substring("macepractice:".length()) : name;
        return bare.equals("mace") || c.getAliases().contains(bare);
    }

    static void say(CommandSender to, String msg, NamedTextColor c) {
        to.sendMessage(Component.text("[철퇴] ", NamedTextColor.GOLD).append(Component.text(msg, c)));
    }

    @Override
    public boolean onCommand(CommandSender sender, Command cmd, String label, String[] args) {
        String sub = args.length == 0 ? "" : args[0];
        if (sub.equals("순위")) {
            showRank(sender, args.length > 1 ? args[1] : "점수");
            return true;
        }
        if (!(sender instanceof Player p)) {
            say(sender, "게임 안에서만 쓸 수 있습니다. (콘솔은 순위만)", NamedTextColor.RED);
            return true;
        }
        Session s = session(p);
        switch (sub) {
            case "" -> {
                if (s == null) enter(p);
                else openMenu(s);
            }
            case "입장" -> enter(p);
            case "나가기" -> leave(p);
            case "메뉴", "도전" -> {
                if (s == null) say(p, "먼저 /철퇴 입장", NamedTextColor.RED);
                else if (sub.equals("메뉴")) openMenu(s);
                else s.toggleChallenge();
            }
            case "기록" -> showStats(p);
            default -> {
                return false;
            }
        }
        return true;
    }

    private void showStats(Player p) {
        Stats.Entry e = stats.get(p.getUniqueId());
        e.name = p.getName();
        int total = e.smashes + e.misses;
        say(p, String.format("내려찍기 %d회, 헛침 %d회 (성공률 %d%%)", e.smashes, e.misses,
                total == 0 ? 0 : Math.round(100f * e.smashes / total)), NamedTextColor.WHITE);
        for (Stats.Rank r : Stats.Rank.values()) say(p, "최고 " + r.label + ": " + r.format(e), NamedTextColor.WHITE);
    }

    private void showRank(CommandSender to, String label) {
        for (Stats.Rank r : Stats.Rank.values()) {
            if (!r.label.equals(label)) continue;
            List<Stats.Entry> top = stats.top(r, 10);
            say(to, r.label + " 순위" + (top.isEmpty() ? ": 아직 기록이 없습니다." : ""), NamedTextColor.GOLD);
            for (int i = 0; i < top.size(); i++) {
                say(to, (i + 1) + ". " + top.get(i).name + " — " + r.format(top.get(i)), NamedTextColor.WHITE);
            }
            return;
        }
        say(to, "순위 종류: 점수, 대미지, 콤보, 높이", NamedTextColor.RED);
    }

    @Override
    public List<String> onTabComplete(CommandSender sender, Command cmd, String label, String[] args) {
        if (args.length == 1) return SUBS.stream().filter(x -> x.startsWith(args[0])).toList();
        if (args.length == 2 && args[0].equals("순위")) {
            List<String> out = new ArrayList<>();
            for (Stats.Rank r : Stats.Rank.values()) if (r.label.startsWith(args[1])) out.add(r.label);
            return out;
        }
        return List.of();
    }
}
