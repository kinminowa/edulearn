/** Builds the camera occupancy grid off the main thread so world loading stays fast. */
import { OccupancyGrid } from './camera_clearance.mjs';

self.onmessage=({data:{positions,index}})=>{
  const grid=OccupancyGrid.fromTriangles(positions,index);
  self.postMessage(grid,[grid.bits.buffer]);
};
