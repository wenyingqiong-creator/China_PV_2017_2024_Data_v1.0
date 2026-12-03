// ****************************************************
// Supervised Classification: PV vs Other (模型迁移跨年预测版) - 困难负样本优化版
// ****************************************************

// ============= 0. 设置研究区域 =============
// 如果想预测安徽省，代码：
//var geometry = ee.FeatureCollection('projects/ee-tangxiaoqin/assets/AH/AH_shp');

// 或者，如果想预测省，替换为这行代码：
var geometry = ee.FeatureCollection('projects/ee-tangxiaoqin/assets/HN/henan');
Map.centerObject(geometry, 10);

// ============= 1. 加载 CSV 点样本 =============
var points = ee.FeatureCollection('projects/ee-tangxiaoqin/assets/balanced_60000_points');
print('原始点数据', points.limit(10));

// ============= 2. 设置 landcover =============
var gcps = points.map(function(f){
  return f.set('landcover', f.get('class'));  // 使用已有 0/1
});

// ============= 3. 使用基础样本点 + 自动抽样保护 =============
// 1) 所有 class=1 (PV)
var pvSample = gcps.filter(ee.Filter.eq('landcover', 1));
// 2) 新增 CSV 点：class=0
var newZero = ee.FeatureCollection('projects/ee-tangxiaoqin/assets/points_with_lonlat1')
                 .map(function(f){return f.set('landcover', 0);});
// 3) 所有原始 class=0 点
var originalZero = gcps.filter(ee.Filter.eq('landcover', 0));
// 4) 合并新增 0 类点和原始 0 类点
var zeroSample = newZero.merge(originalZero);
// 5) 合并基础样本
var baseGCPS = pvSample.merge(zeroSample);
var totalBaseCount = baseGCPS.size();
print('原始基础样本总数:', totalBaseCount);

// ============= 自动抽样机制 (仅针对基础海量样本) =============
var maxSafePoints = 40000; // 可调整安全上限
var ratio = ee.Number(maxSafePoints).divide(totalBaseCount);
var sampledLimited = ee.Algorithms.If(
  totalBaseCount.gt(maxSafePoints),
  baseGCPS.randomColumn('rand', 42).filter(ee.Filter.lt('rand', ratio)),
  baseGCPS
);
var limitedBaseGCPS = ee.FeatureCollection(sampledLimited);
print('抽样限制后的基础样本数:', limitedBaseGCPS.size());

// ---> 【核心修改部分开始】 <---
// ============= 3.5 导入并合并 ArcGIS Pro 困难负样本 =============
// 注意：请将下面的路径替换为你实际在 GEE Assets 中上传的 Shapefile 路径！
var proHardNegatives = ee.FeatureCollection('projects/globalpvproject/assets/Henan_Hard_Negatives')
  .map(function(f){
    // 双重保险：强制设置这些困难样本的 landcover 为 0 (非光伏)
    return f.set('landcover', 0); 
  });
print('加入的 ArcGIS Pro 困难负样本数量:', proHardNegatives.size());

// 将高价值的困难负样本与限制数量后的基础样本合并，构成最终训练集
var sampledGCPS = limitedBaseGCPS.merge(proHardNegatives);
print('★★★ 最终用于训练的样本总数:', sampledGCPS.size());
// ---> 【核心修改部分结束】 <---


// ==========================================================
// 核心修改部分：拆分【训练年份】与【预测目标年份】
// ==========================================================

// ============= 4. 加载用于训练的 2024 年影像 =============
var trainYear = 2024;
var trainStartDate = ee.Date.fromYMD(trainYear, 1, 1);
var trainEndDate   = trainStartDate.advance(1, 'year');

var trainEmbeddings = ee.ImageCollection('GOOGLE/SATELLITE_EMBEDDING/V1/ANNUAL')
  .filterDate(trainStartDate, trainEndDate)
  .filterBounds(geometry);
var baseTrainImage = trainEmbeddings.mosaic(); 

// 加载并计算地形特征
var srtm = ee.Image('USGS/SRTMGL1_003'); // 加载 30m SRTM DEM
var elevation = srtm.select('elevation'); // 提取高程
var slope = ee.Terrain.slope(elevation);  // 计算坡度
var hillshade = ee.Terrain.hillshade(elevation); // 计算山体阴影

// 特征叠加组合 (64维特征 + 3维地形特征)
var trainEmbeddingsImage = baseTrainImage.addBands(elevation)
                                         .addBands(slope)
                                         .addBands(hillshade);


// ============= 5. 在 2024 年影像上提取特征并拆分数据集 =============
var samples = trainEmbeddingsImage.sampleRegions({
  collection: sampledGCPS, 
  properties: ['landcover'],
  scale: 10,
  tileScale: 4,
  geometries: true // 【⚠️核心修复】：必须设为 true，确保导出的验证点带有经纬度坐标
});

// 拆分 70% 训练集 + 30% 验证集
var withRandom = samples.randomColumn('rand', 42);
var trainingSet = withRandom.filter(ee.Filter.lt('rand', 0.7));
var validationSet = withRandom.filter(ee.Filter.gte('rand', 0.7));

// ============= 6. 训练分类器 (基于2024年数据) =============
var classifier = ee.Classifier.smileRandomForest({
  numberOfTrees: 300, 
  seed: 42
}).train({
  features: trainingSet,
  classProperty: 'landcover',
  inputProperties: trainEmbeddingsImage.bandNames() 
});

// ============= 7. 评估 2024 年模型准确度 =============
var validated = validationSet.classify(classifier);
var cm = validated.errorMatrix('landcover', 'classification');
print('2024 Model Confusion Matrix:', cm);
print('2024 Model Overall Accuracy (OA):', cm.accuracy());
print('2024 Model Kappa:', cm.kappa());

var cmArray = ee.Array(cm.array());
var TN = cmArray.get([0,0]); var FP = cmArray.get([0,1]);
var FN = cmArray.get([1,0]); var TP = cmArray.get([1,1]);

var precision = TP.divide(TP.add(FP));
var recall = TP.divide(TP.add(FN));
var f1 = precision.multiply(recall).multiply(2).divide(precision.add(recall));
print('Precision:', precision);
print('Recall:', recall);
print('F1-score:', f1);


// ==========================================================
// 目标年份预测部分
// ==========================================================

// ============= 8. 设置你要扩展（预测）的目标年份 =============
var targetYear = 2024; 
var targetStartDate = ee.Date.fromYMD(targetYear, 1, 1);
var targetEndDate   = targetStartDate.advance(1, 'year');

// ============= 9. 加载目标年份影像 =============
var targetEmbeddings = ee.ImageCollection('GOOGLE/SATELLITE_EMBEDDING/V1/ANNUAL')
  .filterDate(targetStartDate, targetEndDate)
  .filterBounds(geometry);
var baseTargetImage = targetEmbeddings.mosaic(); 

// 目标年份影像也必须进行相同的特征叠加！
var targetEmbeddingsImage = baseTargetImage.addBands(elevation)
                                           .addBands(slope)
                                           .addBands(hillshade);

// ============= 10. 使用 2024 年的分类器对目标年份进行预测 =============
var classifiedTarget = targetEmbeddingsImage.classify(classifier);

// ============= 11. 目标年份可视化 =============
var palette = ['gray','yellow'];
Map.addLayer(classifiedTarget.clip(geometry),
  {min:0, max:1, palette:palette},
  targetYear + ' PV vs Other');

var pvMaskTarget = classifiedTarget.eq(1).selfMask();
Map.addLayer(pvMaskTarget.clip(geometry),
  {min:0, max:1, palette:['yellow']},
  targetYear + ' PV Class');

// ============= 12. 导出目标年份结果到 Google Drive =============
Export.image.toDrive({
  image: classifiedTarget.clip(geometry),
  description: 'PV_Classification_Export_HN' + targetYear,
  folder: 'GEE_Exports_0629',
  fileNamePrefix: 'pv_vs_other_HN' + targetYear, 
  region: geometry,
  scale: 10,
  maxPixels: 1e13,
  fileFormat: 'GeoTIFF'
});

// ==========================================================
// 新增：导出验证点用于 MATLAB 定量消融与基准对比
// ==========================================================

// ============= 13. 导出 2024 年独立验证集 (带经纬度坐标) =============
var valForExport = validationSet.map(function(feature) {
  var coords = feature.geometry().coordinates(); // 提取几何坐标
  return ee.Feature(null, {
    'Province': 'HN',             // 河南缩写 (跑其他省份时请修改此处)
    'Longitude': coords.get(0),   // 经度
    'Latitude': coords.get(1),    // 纬度
    'Actual_Label': feature.get('landcover') // 真实标签 (Ground Truth)
  });
});

Export.table.toDrive({
  collection: valForExport,
  description: 'ValPoints_HN_2024',       // 任务描述
  folder: 'GEE_Exports_Points',           // 保存的 Drive 文件夹名称
  fileNamePrefix: 'ValPoints_HN_2024',    // 导出的文件名
  fileFormat: 'CSV',
  selectors: ['Province', 'Longitude', 'Latitude', 'Actual_Label'] // 只导出有用的四列
});