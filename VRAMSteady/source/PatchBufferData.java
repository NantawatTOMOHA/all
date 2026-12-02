package vramsteady;

import java.nio.ByteBuffer;

import me.zed_0xff.zombie_buddy.Patch;

@Patch(className = "zombie.core.VBO.GLVertexBufferObject", methodName = "bufferData")
public class PatchBufferData {
   @Patch.OnEnter(skipOn = true)
   public static boolean enter(@Patch.This Object self, @Patch.Argument(0) ByteBuffer data) {
      return Steady.bufferData(self, data);
   }

   /** Lets the guard time the stock upload when it compares it with the mod's path. */
   @Patch.OnExit(suppress = Throwable.class)
   public static void exit() {
      Steady.afterStock();
   }
}
