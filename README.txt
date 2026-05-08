Multicurrency Image Recognition & Classification System
Authors:

Abed AlRahman Khalil (315270728)

Rayan Abd Alhalem (325229102)

Overview
This repository contains our MATLAB-based project for analyzing and classifying physical currency. Built entirely on foundational image processing techniques, the system detects, segments, and calculates the total value of mixed coins and banknotes across various lighting conditions. It currently supports Israeli New Shekels (ILS), Euros (EUR), and US Dollars (USD).

Features & Supported Modes
Upon running the system, the user is prompted to select a target currency mode:

ILS Mode: Detects both bills and coins. It calculates physical diameters (auto-calibrating pixels to millimeters) and utilizes bimetal detection.

EUR Mode: Detects bills using a purely algorithmic HSV color-space approach, without relying on reference templates.

USD Mode: Detects bills using Normalized 2D Cross-Correlation to overcome the uniform color, shape, and size of USD notes without requiring external OCR toolboxes.

Mixed Mode: Attempts to identify the currency type first, then routes the object to the appropriate classification pipeline.

Methodology & Key Algorithms
This project demonstrates the practical application of several core computer vision concepts:

Image Preprocessing: Uses adapthisteq (CLAHE) for local illumination correction and contrast enhancement, paired with Gaussian and median filtering for noise reduction prior to edge detection.

Object Segmentation: Uses hybrid mask generation (bwconncomp, regionprops) analyzing area, eccentricity, solidity, and extent to separate rectangular bills from circular coins and background noise.

Coin Detection & Classification (ILS): * Utilizes imfindcircles with robust polarity checks.

Analyzes HSV saturation and Lab color space (b* channel) to differentiate gold vs. silver.

Uses a dynamic 1D size split (Otsu thresholding on radii) to separate 10 Agorot from 0.5 ILS, bypassing absolute calibration drift.

Euro Classification (EUR): Evaluates the median Hue (H) and Saturation (S) of segmented bill patches. It employs a strict overall saturation check to accurately isolate the desaturated 5€ bill from the brightly colored 10€, 20€, 50€, 100€, and 200€ notes.

US Dollar Classification (USD): Because all USD bills share identical dimensions and color palettes, the system implements a custom digit-hunter. It extracts Canny edges from the detected bills and uses normxcorr2 to slide micro-templates of digits over the corners, locating the maximum mathematical correlation peak to determine the denomination.

Setup & Requirements
Clone or download the repository to your local machine or MATLAB Online workspace.

The Image Processing Toolbox is required.

Ensure the following files are located in the exact same directory as main.m:

All associated .m function scripts.

The 7 USD digit micro-templates: digit_1.jpg, digit_2.jpg, digit_5.jpg, digit_10.jpg, digit_20.jpg, digit_50.jpg, and digit_100.jpg.

Usage
Open MATLAB and set your Current Folder to the project directory.

Run main.m from the Command Window or Editor.

Select your desired target currency mode from the UI popup menu.

Select a test image when prompted by the file explorer.

The system will process the image, overlay bounding boxes and labels onto the figure, and print a detailed breakdown of the calculated total value to the Command Window.