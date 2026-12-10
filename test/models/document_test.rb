require "test_helper"

class DocumentTest < ActiveSupport::TestCase
  def doc_with(filename, content_type)
    blob = ActiveStorage::Blob.create_and_upload!(io: StringIO.new("x"), filename: filename, content_type: content_type)
    Document.new.tap { |d| d.file.attach(blob) }
  end

  test "Word files use Cloudinary's raw type, with the extension kept" do
    doc = doc_with("contract.docx", "application/vnd.openxmlformats-officedocument.wordprocessingml.document")
    key = doc.file.blob.key
    assert_match %r{/raw/upload/.*#{key}\.docx\z}, doc.file_url
    assert_equal doc.file_url, doc.download_url
    assert_match %r{/raw/upload/.*\.doc\z}, doc_with("old.doc", "application/msword").file_url
  end

  test "PDFs and pictures use the image type, and downloads add the attachment flag" do
    [["contract.pdf", "application/pdf"], ["id.jpg", "image/jpeg"]].each do |name, type|
      doc = doc_with(name, type)
      assert_match %r{/image/upload/}, doc.file_url
      assert_no_match(/fl_attachment/, doc.file_url)
      assert_match %r{/image/upload/fl_attachment/}, doc.download_url
    end
  end

  test "no file, no links" do
    assert_nil Document.new.file_url
    assert_nil Document.new.download_url
  end
end
