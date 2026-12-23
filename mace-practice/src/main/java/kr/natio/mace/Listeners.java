package kr.natio.mace;

import com.destroystokyo.paper.event.player.PlayerAdvancementCriterionGrantEvent;
import net.kyori.adventure.text.Component;
import net.kyori.adventure.text.format.NamedTextColor;
import org.bukkit.entity.Player;
import org.bukkit.event.Cancellable;
import org.bukkit.event.EventHandler;
import org.bukkit.event.EventPriority;
import org.bukkit.event.Listener;
import org.bukkit.event.block.BlockBreakEvent;
import org.bukkit.event.block.BlockPlaceEvent;
import org.bukkit.event.entity.CreatureSpawnEvent;
import org.bukkit.event.entity.EntityDamageByEntityEvent;
import org.bukkit.event.entity.EntityDamageEvent;
import org.bukkit.event.entity.EntityDeathEvent;
import org.bukkit.event.entity.FoodLevelChangeEvent;
import org.bukkit.event.entity.PlayerDeathEvent;
import org.bukkit.event.inventory.InventoryClickEvent;
import org.bukkit.event.inventory.InventoryDragEvent;
import org.bukkit.event.player.PlayerChangedWorldEvent;
import org.bukkit.event.player.PlayerCommandPreprocessEvent;
import org.bukkit.event.player.PlayerDropItemEvent;
import org.bukkit.event.player.PlayerInteractEvent;
import org.bukkit.event.player.PlayerJoinEvent;
import org.bukkit.event.player.PlayerQuitEvent;
import org.bukkit.event.weather.WeatherChangeEvent;

import java.util.Locale;

final class Listeners implements Listener {
    private final MacePractice plugin;

    Listeners(MacePractice plugin) {
        this.plugin = plugin;
    }

    private void cancelInSession(Player p, Cancellable e) {
        if (plugin.session(p) != null) e.setCancelled(true);
    }

    // ── 타격 ──

    @EventHandler(priority = EventPriority.HIGH, ignoreCancelled = true)
    public void onDummyDamage(EntityDamageEvent e) {
        // 연습장의 몹은 플레이어가 준 피해만 받는다.
        if (!(e.getEntity() instanceof Player) && e.getEntity().getWorld() == plugin.world
                && !(e instanceof EntityDamageByEntityEvent)) e.setCancelled(true);
    }

    @EventHandler(priority = EventPriority.MONITOR, ignoreCancelled = true)
    public void onHit(EntityDamageByEntityEvent e) {
        // 휩쓸기·바람 구체 같은 간접 피해는 세지 않는다.
        if (!(e.getDamager() instanceof Player p) || e.getCause() != EntityDamageEvent.DamageCause.ENTITY_ATTACK) return;
        Session s = plugin.session(p);
        if (s == null) return;
        Dummy d = s.dummy(e.getEntity());
        if (d != null) s.hit(d, e.getFinalDamage());
    }

    /** 체력 1024를 한 방에 넘겨도 더미는 안 죽는다. */
    @EventHandler
    public void onDummyDeath(EntityDeathEvent e) {
        if (e.getEntity() instanceof Player || e.getEntity().getWorld() != plugin.world) return;
        e.setReviveHealth(MacePractice.maxHealth(e.getEntity()).getValue());
        e.setCancelled(true);
    }

    // ── 플레이어 보호 ──

    @EventHandler(ignoreCancelled = true)
    public void onPlayerDamage(EntityDamageEvent e) {
        if (e.getEntity() instanceof Player p) cancelInSession(p, e);
    }

    @EventHandler
    public void onDeath(PlayerDeathEvent e) {
        Session s = plugin.session(e.getEntity());
        if (s == null) return;
        e.setCancelled(true);
        plugin.later(s::toSpawn);
    }

    @EventHandler
    public void onFood(FoodLevelChangeEvent e) {
        if (e.getEntity() instanceof Player p) cancelInSession(p, e);
    }

    @EventHandler
    public void onDrop(PlayerDropItemEvent e) {
        cancelInSession(e.getPlayer(), e);
    }

    @EventHandler
    public void onBreak(BlockBreakEvent e) {
        cancelInSession(e.getPlayer(), e);
    }

    @EventHandler
    public void onPlace(BlockPlaceEvent e) {
        cancelInSession(e.getPlayer(), e);
    }

    /** 연습으로 진짜 발전과제가 깨지지 않게 한다. */
    @EventHandler
    public void onAdvancement(PlayerAdvancementCriterionGrantEvent e) {
        cancelInSession(e.getPlayer(), e);
    }

    // ── 도구와 메뉴 ──

    @EventHandler
    public void onInteract(PlayerInteractEvent e) {
        Session s = plugin.session(e.getPlayer());
        if (s == null || !e.getAction().isRightClick()) return;
        String id = plugin.kit.id(e.getItem());
        if (id == null) return;
        switch (id) {
            case Kit.LAUNCH -> s.launch();
            case Kit.CHALLENGE -> s.toggleChallenge();
            case Kit.MENU -> plugin.openMenu(s);
            default -> {
                return;
            }
        }
        e.setCancelled(true);
    }

    @EventHandler
    public void onClick(InventoryClickEvent e) {
        if (!(e.getInventory().getHolder(false) instanceof Menu menu)) return;
        e.setCancelled(true);
        if (e.getClickedInventory() == e.getInventory() && e.getWhoClicked() instanceof Player p
                && plugin.session(p) != null) {
            int slot = e.getSlot();
            boolean right = e.isRightClick();
            // 클릭 처리 도중에 창을 닫거나 순간이동하면 안 된다.
            plugin.later(() -> {
                if (plugin.session(p) != null) menu.click(p, slot, right);
            });
        }
    }

    @EventHandler
    public void onDrag(InventoryDragEvent e) {
        if (e.getInventory().getHolder(false) instanceof Menu) e.setCancelled(true);
    }

    @EventHandler(ignoreCancelled = true)
    public void onCommand(PlayerCommandPreprocessEvent e) {
        Player p = e.getPlayer();
        if (!plugin.blockCommands || plugin.session(p) == null || p.hasPermission("macepractice.bypass-commands")) return;
        String name = e.getMessage().substring(1).split(" ", 2)[0].toLowerCase(Locale.ROOT);
        if (plugin.isOwnCommand(name)) return;
        e.setCancelled(true);
        p.sendMessage(Component.text("연습 중에는 쓸 수 없습니다. /철퇴 나가기", NamedTextColor.RED));
    }

    // ── 드나들기 ──

    @EventHandler
    public void onQuit(PlayerQuitEvent e) {
        // 맡긴 짐은 파일에 남아 있고, 다시 들어올 때 돌려준다.
        plugin.drop(e.getPlayer());
    }

    @EventHandler
    public void onJoin(PlayerJoinEvent e) {
        Player p = e.getPlayer();
        if (plugin.vault.has(p.getUniqueId())) plugin.giveBack(p, true);
    }

    @EventHandler
    public void onWorld(PlayerChangedWorldEvent e) {
        Player p = e.getPlayer();
        if (plugin.session(p) == null || p.getWorld() == plugin.world) return;
        // 다른 플러그인이 끌고 나갔다: 자리는 두고 짐만 돌려준다.
        plugin.drop(p);
        plugin.giveBack(p, false);
    }

    // ── 월드 ──

    @EventHandler(ignoreCancelled = true)
    public void onSpawn(CreatureSpawnEvent e) {
        if (e.getLocation().getWorld() == plugin.world
                && e.getSpawnReason() != CreatureSpawnEvent.SpawnReason.CUSTOM) e.setCancelled(true);
    }

    @EventHandler
    public void onWeather(WeatherChangeEvent e) {
        if (e.getWorld() == plugin.world && e.toWeatherState()) e.setCancelled(true);
    }
}
