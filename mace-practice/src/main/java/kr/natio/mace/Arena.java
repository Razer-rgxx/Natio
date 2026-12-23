package kr.natio.mace;

import org.bukkit.Chunk;
import org.bukkit.Location;
import org.bukkit.Material;
import org.bukkit.World;
import org.bukkit.block.Biome;
import org.bukkit.generator.BiomeProvider;
import org.bukkit.generator.ChunkGenerator;
import org.bukkit.generator.WorldInfo;

import java.util.ArrayList;
import java.util.List;
import java.util.Random;
import java.util.concurrent.CompletableFuture;

/** 한 사람이 쓰는 경기장 한 칸. 빈 월드에 멀리 떨어뜨려 놓는다. */
final class Arena {
    static final int FLOOR_Y = 64;
    private static final int SPACING = 512;
    /** 겉날개로 바닥 밖까지 도는 여유. */
    private static final int MARGIN = 40;

    final World world;
    final int slot, cx, radius;

    Arena(World world, int slot, int radius) {
        this.world = world;
        this.slot = slot;
        this.cx = slot * SPACING;
        this.radius = radius;
    }

    /** 바닥이 놓일 청크를 서버를 멈추지 않고 불러온다. 메인 스레드에서 끝난다. */
    CompletableFuture<Void> load() {
        List<CompletableFuture<Chunk>> all = new ArrayList<>();
        for (int x = (cx - radius) >> 4; x <= (cx + radius) >> 4; x++) {
            for (int z = -radius >> 4; z <= radius >> 4; z++) all.add(world.getChunkAtAsync(x, z));
        }
        return CompletableFuture.allOf(all.toArray(CompletableFuture[]::new));
    }

    void build() {
        for (int x = -radius; x <= radius; x++) {
            for (int z = -radius; z <= radius; z++) {
                boolean edge = Math.abs(x) == radius || Math.abs(z) == radius;
                // 떨어질 때 거리감이 잡히도록 5칸 바둑판
                boolean dark = (Math.floorDiv(x, 5) + Math.floorDiv(z, 5)) % 2 == 0;
                Material m = edge ? Material.SEA_LANTERN
                        : dark ? Material.LIGHT_GRAY_CONCRETE : Material.WHITE_CONCRETE;
                world.getBlockAt(cx + x, FLOOR_Y, z).setType(m, false);
            }
        }
    }

    Location at(double x, double z) {
        return new Location(world, cx + 0.5 + x, FLOOR_Y + 1, 0.5 + z);
    }

    Location spawn() {
        Location l = at(0, 7);
        l.setYaw(180);
        return l;
    }

    boolean contains(Location l) {
        return l.getWorld() == world && l.getY() > FLOOR_Y - 8
                && Math.abs(l.getX() - cx) <= radius + MARGIN && Math.abs(l.getZ()) <= radius + MARGIN;
    }

    /** 아무것도 만들지 않는 빈 월드. */
    static final class VoidGenerator extends ChunkGenerator {
        @Override
        public Location getFixedSpawnLocation(World world, Random random) {
            return new Location(world, 0.5, FLOOR_Y + 1, 0.5);
        }

        @Override
        public BiomeProvider getDefaultBiomeProvider(WorldInfo info) {
            return new BiomeProvider() {
                @Override
                public Biome getBiome(WorldInfo i, int x, int y, int z) {
                    return Biome.PLAINS;
                }

                @Override
                public List<Biome> getBiomes(WorldInfo i) {
                    return List.of(Biome.PLAINS);
                }
            };
        }
    }
}
