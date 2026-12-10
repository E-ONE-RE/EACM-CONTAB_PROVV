"Controllo mapping condiviso da MDE e MTE prima della sostituzione delle E.
CLASS /eacm/cl_posting_doc_check DEFINITION PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    TYPES ty_document_map TYPE /eacm/cl_api_acct_doc_read=>ty_document_map.
    TYPES ts_document_map TYPE /eacm/cl_api_acct_doc_read=>ts_document_map.
    CLASS-METHODS read_document_map_checked
      IMPORTING iv_sender_logical_system TYPE csequence
                iv_sender_company_code TYPE csequence
                iv_sender_accounting_document TYPE csequence
                iv_sender_fiscal_year TYPE csequence
      RETURNING VALUE(rs_result) TYPE ts_document_map
      RAISING /eacm/cx_api_error.
  PRIVATE SECTION.
    CLASS-METHODS parse_checked_document_map
      IMPORTING iv_body TYPE string
      RETURNING VALUE(rs_result) TYPE ts_document_map
      RAISING /eacm/cx_api_error.
ENDCLASS.

CLASS /eacm/cl_posting_doc_check IMPLEMENTATION.
  METHOD read_document_map_checked.
    DATA(lv_doc) = CONV string( iv_sender_accounting_document ).
    SHIFT lv_doc LEFT DELETING LEADING '0'.
    IF lv_doc IS INITIAL. lv_doc = '0'. ENDIF.
    DATA(lv_filter) =
      |SenderCompanyCode eq '{ iv_sender_company_code }' and | &&
      |SenderAccountingDocument eq '{ lv_doc }' and | &&
      |SenderFiscalYear eq '{ iv_sender_fiscal_year }'|.
    DATA(lv_uri) = |/CentralFinanceDocumentMapping?$filter={ lv_filter }| &&
      |&$select=CompanyCode,AccountingDocument,FiscalYear&$format=json|.
    DATA lv_body TYPE string.
    TEST-SEAM read_checked_posting_mapping.
      TRY.
          DATA(lv_scenario) = CONV if_com_management=>ty_cscn_id(
            /eacm/cl_api_config=>value_of(
              /eacm/cl_api_acct_doc_read=>mc_param_comm_scenario ) ).
          DATA(lo_destination) = cl_http_destination_provider=>create_by_comm_arrangement(
            comm_scenario = lv_scenario
            service_id = /eacm/cl_api_acct_doc_read=>mapp_service_id ).
          DATA(lo_client) = cl_web_http_client_manager=>create_by_http_destination( lo_destination ).
          DATA(lo_request) = lo_client->get_http_request( ).
          lo_request->set_uri_path( i_uri_path = lv_uri ).
          lo_request->set_header_field( i_name = 'Accept' i_value = 'application/json' ).
          DATA(lo_response) = lo_client->execute( i_method = if_web_http_client=>get ).
          DATA(ls_status) = lo_response->get_status( ).
          lv_body = lo_response->get_text( ).
          lo_client->close( ).
          IF ls_status-code <> 200.
            RAISE EXCEPTION TYPE /eacm/cx_api_error
              EXPORTING iv_context = |Verifica mapping contabile: HTTP { ls_status-code } { ls_status-reason }|
                        iv_http_status = ls_status-code.
          ENDIF.
        CATCH /eacm/cx_api_error INTO DATA(lx_api).
          RAISE EXCEPTION lx_api.
        CATCH cx_root INTO DATA(lx_http).
          RAISE EXCEPTION TYPE /eacm/cx_api_error
            EXPORTING previous = lx_http iv_context = 'Servizio di verifica mapping contabile non disponibile.'.
      ENDTRY.
    END-TEST-SEAM.
    rs_result = parse_checked_document_map( lv_body ).
  ENDMETHOD.

  METHOD parse_checked_document_map.
    TYPES tt_map TYPE STANDARD TABLE OF ty_document_map WITH EMPTY KEY.
    TYPES: BEGIN OF ty_checked_response,
             value TYPE tt_map,
             BEGIN OF d,
               results TYPE tt_map,
             END OF d,
           END OF ty_checked_response.
    DATA ls_response TYPE ty_checked_response.
    TRY.
        "Accettare solo una collection JSON OData, anche se vuota.
        IF NOT contains( val = iv_body regex = `^\s*\{` )
           OR ( NOT contains( val = iv_body regex = `"value"\s*:\s*\[` )
            AND NOT contains( val = iv_body regex = `"results"\s*:\s*\[` ) ).
          RAISE EXCEPTION TYPE /eacm/cx_api_error
            EXPORTING iv_context = 'Risposta mapping contabile non valida: verifica contabile interrotta.'.
        ENDIF.
        "Il parser sXML verifica l'intero JSON, anche quando il mapper e permissivo.
        DATA(reader) = cl_sxml_string_reader=>create(
          cl_abap_conv_codepage=>create_out( )->convert( iv_body ) ).
        DO.
          reader->next_node( ).
          IF reader->node_type = if_sxml_node=>co_nt_final. EXIT. ENDIF.
        ENDDO.
        /ui2/cl_json=>deserialize(
          EXPORTING json = iv_body pretty_name = /ui2/cl_json=>pretty_mode-camel_case
          CHANGING data = ls_response ).
      CATCH /eacm/cx_api_error INTO DATA(lx_api).
        RAISE EXCEPTION lx_api.
      CATCH cx_root INTO DATA(lx_parse).
        RAISE EXCEPTION TYPE /eacm/cx_api_error
          EXPORTING previous = lx_parse iv_context = 'Risposta mapping contabile non leggibile.'.
    ENDTRY.
    DATA(lt_map) = ls_response-value.
    APPEND LINES OF ls_response-d-results TO lt_map.
    IF lines( lt_map ) > 1.
      RAISE EXCEPTION TYPE /eacm/cx_api_error
        EXPORTING iv_context = 'Mapping contabile ambiguo: sostituzione della richiesta non consentita.'.
    ENDIF.
    IF lt_map IS INITIAL. RETURN. ENDIF.
    rs_result = lt_map[ 1 ].
    IF rs_result-AccountingDocument IS INITIAL.
      RAISE EXCEPTION TYPE /eacm/cx_api_error
        EXPORTING iv_context = 'Mapping contabile incompleto: sostituzione della richiesta non consentita.'.
    ENDIF.
  ENDMETHOD.
ENDCLASS.

