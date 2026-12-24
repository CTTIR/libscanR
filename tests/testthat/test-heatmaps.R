test_that("heatmaps preserve geometry, all acquired channels and key alignment", {
  x <- ls_simulate_scans()
  notes <- x$sample_info[c("sample_id","level","series","pass")]
  for (mode in c("shape","raw")) {
    d <- ls_discover(x, mode = mode, unit = "scan")
    h <- ls_heatmap_data(d, annotations = notes[rev(seq_len(nrow(notes))), ], n_bins = 13L)
    idx <- d$tree$order
    expect_identical(h$metadata$sample_id, d$scores$sample_id[idx])
    expect_equal(h$distance, as.matrix(d$distances)[idx,idx])
    expect_null(h$elements)
    expect_equal(h$metadata$level, notes$level[seq(2,234,by = 13)][idx])
    expect_identical(h$metadata$unit_id, idx)
    expect_identical(unlist(Map(seq.int,h$bins$first,h$bins$last)), seq_len(x$n_channels))
    expect_equal(nrow(h$overview), 13)
    means <- rowsum(x$intensity_matrix[x$sample_info$included, ], d$assignments$unit_id) / 12
    if (mode == "shape") {
      means <- means - apply(means, 1, median)
      means <- means / sqrt(rowSums(means^2))
    }
    expect_equal(unname(h$regions), unname(t(means[idx,match(h$ranking$wavelength_nm,x$wavelength)])))
    b <- h$bins[1, ]
    expect_equal(unname(h$overview[1, ]),unname(rowMeans(means[idx,b$first:b$last])))
    expect_identical(ls_heatmap_data(d)$metadata$sample_id,h$metadata$sample_id)
  }
  expect_error(ls_heatmap_data(d,annotations=notes[-2,]),"Missing annotation")
  expect_error(ls_heatmap_data(d,annotations=rbind(notes,notes[1,])),"unique")
  notes$level[2] <- "other"
  expect_error(ls_heatmap_data(d,annotations=notes),"constant")
  expect_error(ls_heatmap_data(d,n_bins=0),"n_bins")
  expect_error(ls_heatmap_data(list()),"unchanged")
})

test_that("the tree is fixed before attaching signed, supported line contrasts", {
  x <- ls_simulate_scans()
  d <- ls_discover(x,unit = "scan")
  ref <- data.frame(element=c("Demo","Quiet","Unknown"),wavelength_nm=c(412,413,509))
  p <- ls_probe_elements(x,d,ref)
  a <- ls_heatmap_data(d,p,order = "acquisition")
  expect_equal(nrow(a$lines),3)
  expect_equal(dim(a$elements),c(2,18))
  expect_true(any(a$elements < 0))
  expect_equal(unname(a$elements[1,]),colMeans(matrix(p$values$contrast[p$values$line_id==1],nrow=12)))
  p$values <- p$values[rev(seq_len(nrow(p$values))),]
  b <- ls_heatmap_data(d,p)
  expect_identical(b$elements,a$elements[,d$tree$order])
  expect_identical(b$regions,a$regions[,d$tree$order])
  expect_error(ls_heatmap_data(ls_discover(x,mode="raw",unit="scan"),p),"same discovery")
  p$values <- p$values[-1,]
  expect_error(ls_heatmap_data(d,p),"one aligned")
  unsupported <- ls_probe_elements(x,d,ref[3,])
  expect_null(ls_heatmap_data(d,unsupported)$elements)
})

test_that("no bin spans a detector gap and row z handles constants", {
  x <- ls_dataset(lapply(1:6,function(i) ls_spectrum(c(1:6,40:45), (i+1) * (1:12))))
  d <- ls_discover(x,mode="raw")
  h <- ls_heatmap_data(d,n_bins=1L)
  expect_equal(h$bins$first,c(1,7))
  expect_equal(h$bins$last,c(6,12))
  expect_equal(unname(h$overview[1,]),3.5*(1:6+1)[d$tree$order])
  expect_equal(.heatmap_z(matrix(1,2,4)),matrix(0,2,4))
  expect_equal(unname(.heatmap_z(matrix(1:3,1))),matrix(c(-1,0,1),1))
})

test_that("rendering keeps the declared order across rows and panels", {
  skip_if_not_installed("ComplexHeatmap")
  skip_if_not_installed("circlize")
  x <- ls_simulate_scans()
  d <- ls_discover(x,unit="scan")
  p <- ls_probe_elements(x,d,data.frame(element="Demo",wavelength_nm=412))
  tmp <- tempfile(fileext = ".pdf")
  grDevices::pdf(tmp,width=12,height=8)
  on.exit({grDevices::dev.off(); unlink(tmp)},add=TRUE)
  h <- ls_heatmap_data(d,p,annotations=x$sample_info[c("sample_id","series","level","pass")])
  labs <- stats::setNames(paste("S",1:18),d$scores$sample_id)
  for (view in c("combined","distance","overview")) {
    a <- ComplexHeatmap::draw(ls_plot_heatmap(h,view,labels=labs))
    expect_identical(ComplexHeatmap::column_order(a),h$metadata$unit_id)
    if (view == "distance") expect_identical(ComplexHeatmap::row_order(a),seq_len(18))
  }
  acq <- ls_heatmap_data(d,order="acquisition")
  expect_identical(ComplexHeatmap::column_order(ComplexHeatmap::draw(ls_plot_heatmap(acq))),1:18)
  expect_error(ls_plot_heatmap(acq,"elements"),"supported line")
  expect_error(ls_plot_heatmap(acq,labels=labs[-1]),"display labels")
  expect_error(ls_plot_heatmap(acq,clip=0),"clip")
  h$metadata <- h$metadata[18:1,]
  expect_error(ls_plot_heatmap(h),"aligned")
})
