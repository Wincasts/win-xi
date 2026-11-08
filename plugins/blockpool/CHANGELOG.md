# Changelog

## 0.2

- Every state block made or captured on the device holds a reference to the vertex buffers, index buffer and textures bound at its capture, let go when the block is deleted, put back, captured again or the device reset. DXVK's d3d8 copies them into the block as bare pointers: Ashita's block, applied after its text was drawn, bound a vertex buffer the game had let go of on a zone change and the text's draw had destroyed, and the next change of stream 0 called through the dead buffer (lens unloaded for an access violation at d3d8.dll+0x3080D, Lower Jeuno 2026-11-07 and Qufim 2026-11-08). `/blockpool` also says how many references are held.

## 0.1

- First version: `CreateStateBlock` for `D3DSBT_ALL` and `D3DSBT_VERTEXSTATE` answered from a pool of captured blocks, `DeleteStateBlock` of a pooled block puts it back, `Reset` deletes the idle pool. `/blockpool` for the counts. In game 2026-10-27 11:24: the arena stopped growing within a minute, from 26,000 light records a minute to none.
