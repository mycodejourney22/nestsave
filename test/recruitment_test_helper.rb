# Shared helpers for the recruitment tests.
module RecruitmentTestHelper
  def pdf_upload(name = "cv.pdf")
    Rack::Test::UploadedFile.new(file_fixture(name), "application/pdf")
  end

  def docx_upload
    Rack::Test::UploadedFile.new(file_fixture("cv.docx"),
                                 "application/vnd.openxmlformats-officedocument.wordprocessingml.document")
  end

  def attach_cv(application, name = "cv.pdf")
    application.cv.attach(io: file_fixture(name).open, filename: name, content_type: "application/pdf")
    application
  end

  def big_pdf_upload
    file = Tempfile.new(["big", ".pdf"])
    file.binmode
    file.write("%PDF-1.4\n")
    file.write("0" * (10.megabytes + 10))
    file.rewind
    Rack::Test::UploadedFile.new(file.path, "application/pdf")
  end

  def apply_params(overrides = {})
    { application: { first_name: "Tolu", last_name: "Adeyemi", email: "tolu@example.test",
                     phone: "07700 900000", cover_letter: "Hello", cv: pdf_upload, consent: "1" }.merge(overrides) }
  end
end
