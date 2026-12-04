package com.winlator.renderer;

public class ViewTransformation {
    public int viewOffsetX;
    public int viewOffsetY;
    public int viewWidth;
    public int viewHeight;
    public float aspect;
    public float sceneScaleX;
    public float sceneScaleY;
    public float sceneOffsetX;
    public float sceneOffsetY;

    // Offset of the shown part of the screen, added after the inverse view transform.
    public int cropX;
    public int cropY;

    // Fits crop {x, y, w, h} of a screenWidth x screenHeight screen into the view.
    public void update(int outerWidth, int outerHeight, int screenWidth, int screenHeight, int[] crop) {
        if (crop == null || crop[2] <= 0 || crop[3] <= 0) {
            update(outerWidth, outerHeight, screenWidth, screenHeight);
            cropX = 0;
            cropY = 0;
            return;
        }
        int cw = crop[2], ch = crop[3];
        aspect = Math.min((float)outerWidth / cw, (float)outerHeight / ch);
        viewWidth = (int)Math.ceil(cw * aspect);
        viewHeight = (int)Math.ceil(ch * aspect);
        viewOffsetX = (int)((outerWidth - cw * aspect) * 0.5f);
        viewOffsetY = (int)((outerHeight - ch * aspect) * 0.5f);
        cropX = crop[0];
        cropY = crop[1];
        // Renderer maps screen x to surface pixel (sceneOffsetX + x * sceneScaleX) / screenWidth * outerWidth.
        sceneScaleX = aspect * screenWidth / outerWidth;
        sceneScaleY = aspect * screenHeight / outerHeight;
        sceneOffsetX = ((outerWidth - cw * aspect) * 0.5f - cropX * aspect) * screenWidth / outerWidth;
        sceneOffsetY = ((outerHeight - ch * aspect) * 0.5f - cropY * aspect) * screenHeight / outerHeight;
    }

    public void update(int outerWidth, int outerHeight, int innerWidth, int innerHeight) {
        aspect = Math.min((float)outerWidth / innerWidth, (float)outerHeight / innerHeight);
        viewWidth = (int)Math.ceil(innerWidth * aspect);
        viewHeight = (int)Math.ceil(innerHeight * aspect);
        viewOffsetX = (int)((outerWidth - innerWidth * aspect) * 0.5f);
        viewOffsetY = (int)((outerHeight - innerHeight * aspect) * 0.5f);

        sceneScaleX = (innerWidth * aspect) / outerWidth;
        sceneScaleY = (innerHeight * aspect) / outerHeight;
        sceneOffsetX = (innerWidth - innerWidth * sceneScaleX) * 0.5f;
        sceneOffsetY = (innerHeight - innerHeight * sceneScaleY) * 0.5f;
    }
}
