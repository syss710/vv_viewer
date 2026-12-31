/**
 * Copyright (C) 2012 Iordan Iordanov
 * Copyright (C) 2009 Michael A. MacDonald
 * <p>
 * This is free software; you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation; either version 2 of the License, or
 * (at your option) any later version.
 * <p>
 * This software is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU General Public License for more details.
 * <p>
 * You should have received a copy of the GNU General Public License
 * along with this software; if not, write to the Free Software
 * Foundation, Inc., 59 Temple Place - Suite 330, Boston, MA  02111-1307,
 * USA.
 */

package com.iiordanov.bVNC;

import android.graphics.Matrix;
import android.widget.ImageView.ScaleType;

import com.undatech.remoteClientUi.R;

/**
 * Scales the remote framebuffer uniformly so that it fills the whole view, cropping whatever
 * falls outside of it and allowing the user to pan to the cropped parts. In contrast to
 * fit-to-screen this leaves no black bars when the remote aspect ratio differs from the screen.
 */
class CropFillScaling extends AbstractScaling {

    static final String TAG = "CropFillScaling";
    int canvasXOffset;
    int canvasYOffset;
    float scaling;
    float minimumScale;
    private final Matrix matrix;

    CropFillScaling() {
        super(R.id.itemFillScreen, ScaleType.CENTER_CROP);
        matrix = new Matrix();
        scaling = 1;
    }

    @Override
    int getDefaultHandlerId() {
        return R.id.itemInputDragPanZoomMouse;
    }

    @Override
    public boolean isAbleToPan() {
        return true;
    }

    @Override
    boolean isValidInputMode(int mode) {
        return true;
    }

    @Override
    public float getZoomFactor() {
        return scaling;
    }

    private void resetMatrix() {
        matrix.reset();
        matrix.preTranslate(canvasXOffset, canvasYOffset);
    }

    private void resolveZoom(RemoteCanvas canvas) {
        resetMatrix();
        matrix.postScale(scaling, scaling);
        canvas.setImageMatrix(matrix);
    }

    @Override
    void setScaleTypeForActivity(RemoteCanvasActivity activity) {
        super.setScaleTypeForActivity(activity);
        RemoteCanvas canvas = activity.getCanvas();
        if (canvas == null || canvas.myDrawable == null)
            return;
        int fbWidth = canvas.myDrawable.fbWidth();
        int fbHeight = canvas.myDrawable.fbHeight();
        int viewWidth = canvas.getWidth();
        int viewHeight = canvas.getHeight();
        if (fbWidth <= 0 || fbHeight <= 0 || viewWidth <= 0 || viewHeight <= 0)
            return;
        canvasXOffset = -canvas.getCenteredXOffset();
        canvasYOffset = -canvas.getCenteredYOffset();
        canvas.computeShiftFromFullToView();
        minimumScale = canvas.myDrawable.getMinimumScale();
        // Use the larger of the two ratios so the image covers the whole view.
        scaling = Math.max((float) viewWidth / fbWidth, (float) viewHeight / fbHeight);
        resolveZoom(canvas);
        canvas.absolutePan((int) ((fbWidth - viewWidth / scaling) / 2),
                (int) ((fbHeight - viewHeight / scaling) / 2));
    }
}
