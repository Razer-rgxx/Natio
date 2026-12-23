package kr.natio.mace;

import org.bukkit.Bukkit;
import org.bukkit.GameMode;
import org.bukkit.Location;
import org.bukkit.World;
import org.bukkit.configuration.file.YamlConfiguration;
import org.bukkit.entity.Player;
import org.bukkit.inventory.ItemStack;
import org.bukkit.potion.PotionEffect;

import java.io.File;
import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.StandardCopyOption;
import java.util.ArrayList;
import java.util.Base64;
import java.util.List;
import java.util.UUID;

/**
 * 입장 전 상태(인벤토리, 위치, 체력 ...)를 파일로 맡아 둔다.
 * 파일은 완전히 되돌린 뒤에만 지우므로, 서버가 죽어도 다음 접속 때 돌려준다.
 */
final class Vault {
    private final File dir;

    Vault(File dir) {
        this.dir = dir;
    }

    private File file(UUID id) {
        return new File(dir, id + ".yml");
    }

    boolean has(UUID id) {
        return file(id).exists();
    }

    void discard(UUID id) throws IOException {
        Files.deleteIfExists(file(id).toPath());
    }

    void store(Player p) throws IOException {
        YamlConfiguration y = new YamlConfiguration();
        Location l = p.getLocation();
        y.set("world", l.getWorld().getName());
        y.set("x", l.getX());
        y.set("y", l.getY());
        y.set("z", l.getZ());
        y.set("yaw", (double) l.getYaw());
        y.set("pitch", (double) l.getPitch());
        y.set("items", Base64.getEncoder().encodeToString(ItemStack.serializeItemsAsBytes(p.getInventory().getContents())));
        y.set("held", p.getInventory().getHeldItemSlot());
        y.set("gamemode", p.getGameMode().name());
        y.set("allow-flight", p.getAllowFlight());
        y.set("flying", p.isFlying());
        y.set("health", p.getHealth());
        y.set("food", p.getFoodLevel());
        y.set("saturation", (double) p.getSaturation());
        y.set("exhaustion", (double) p.getExhaustion());
        y.set("level", p.getLevel());
        y.set("exp", (double) p.getExp());
        y.set("fire", p.getFireTicks());
        y.set("effects", new ArrayList<>(p.getActivePotionEffects()));

        Files.createDirectories(dir.toPath());
        File tmp = new File(dir, p.getUniqueId() + ".tmp");
        y.save(tmp);
        Files.move(tmp.toPath(), file(p.getUniqueId()).toPath(), StandardCopyOption.REPLACE_EXISTING);
    }

    /** @param teleport 원래 자리로도 보낼지 (이미 다른 월드로 나간 경우엔 false) */
    void restore(Player p, boolean teleport) throws Exception {
        YamlConfiguration y = new YamlConfiguration();
        y.load(file(p.getUniqueId()));
        ItemStack[] items = ItemStack.deserializeItemsFromBytes(Base64.getDecoder().decode(y.getString("items", "")));

        // 월드별 인벤토리 플러그인이 있어도 덮어쓰이지 않게 이동을 먼저 한다.
        if (teleport) {
            World w = Bukkit.getWorld(y.getString("world", ""));
            Location to = w == null ? Bukkit.getWorlds().get(0).getSpawnLocation()
                    : new Location(w, y.getDouble("x"), y.getDouble("y"), y.getDouble("z"),
                    (float) y.getDouble("yaw"), (float) y.getDouble("pitch"));
            p.leaveVehicle();
            p.setFallDistance(0);
            if (!p.teleport(to)) p.teleport(Bukkit.getWorlds().get(0).getSpawnLocation());
        }
        p.getInventory().clear();
        p.getInventory().setContents(items);
        p.getInventory().setHeldItemSlot(y.getInt("held"));

        for (PotionEffect e : new ArrayList<>(p.getActivePotionEffects())) p.removePotionEffect(e.getType());
        List<?> effects = y.getList("effects", List.of());
        for (Object o : effects) if (o instanceof PotionEffect e) p.addPotionEffect(e);

        p.setGameMode(GameMode.valueOf(y.getString("gamemode", "SURVIVAL")));
        p.setAllowFlight(y.getBoolean("allow-flight"));
        p.setFlying(p.getAllowFlight() && y.getBoolean("flying"));
        double max = MacePractice.maxHealth(p).getValue();
        p.setHealth(Math.max(1, Math.min(max, y.getDouble("health", max))));
        p.setFoodLevel(y.getInt("food", 20));
        p.setSaturation((float) y.getDouble("saturation"));
        p.setExhaustion((float) y.getDouble("exhaustion"));
        p.setLevel(y.getInt("level"));
        p.setExp((float) y.getDouble("exp"));
        p.setFireTicks(y.getInt("fire"));
        p.setFallDistance(0);
        p.resetPlayerTime();
        p.updateInventory();
        p.saveData();
        discard(p.getUniqueId());
    }
}
